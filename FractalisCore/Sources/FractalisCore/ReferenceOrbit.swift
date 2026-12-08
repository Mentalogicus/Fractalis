import Foundation

/// Compact 8-byte `(x, y)` pair matching Metal's `float2` layout for GPU reference orbit buffers.
public struct Float2Point: Equatable, Sendable {
  public var x: Float
  public var y: Float

  public init(x: Float, y: Float) {
    self.x = x
    self.y = y
  }
}

/// Parameters needed to trace a high-precision CPU reference orbit for GPU perturbation rendering.
public struct ReferenceOrbitRequest: Equatable, Sendable {
  public let fractal: FractalKind
  public let centerReal: BigFloat
  public let centerImag: BigFloat
  public let juliaReal: BigFloat
  public let juliaImag: BigFloat
  public let scalePerPixel: BigFloat
  public let viewportSize: Size2D
  public let maxIterations: Int
  public let precisionBits: Int

  public init(
    fractal: FractalKind,
    centerReal: BigFloat,
    centerImag: BigFloat,
    juliaReal: BigFloat,
    juliaImag: BigFloat,
    scalePerPixel: BigFloat,
    viewportSize: Size2D,
    maxIterations: Int,
    precisionBits: Int
  ) {
    self.fractal = fractal
    self.centerReal = centerReal
    self.centerImag = centerImag
    self.juliaReal = juliaReal
    self.juliaImag = juliaImag
    self.scalePerPixel = scalePerPixel
    self.viewportSize = viewportSize
    self.maxIterations = max(1, maxIterations)
    self.precisionBits = precisionBits
  }
}

/// High-precision CPU reference orbit (`Z_0, Z_1, ...`) used to drive GPU perturbation rendering.
public struct ReferenceOrbit: Equatable, Sendable {
  public let fractal: FractalKind
  public let refReal: BigFloat
  public let refImag: BigFloat
  public let points: [Float2Point]
  public let escaped: Bool
  public let maxIterations: Int

  public var length: Int {
    points.count
  }

  public init(
    fractal: FractalKind,
    refReal: BigFloat,
    refImag: BigFloat,
    points: [Float2Point],
    escaped: Bool,
    maxIterations: Int
  ) {
    self.fractal = fractal
    self.refReal = refReal
    self.refImag = refImag
    self.points = points
    self.escaped = escaped
    self.maxIterations = maxIterations
  }

  /// Computes a reference orbit for Mandelbrot or Julia at arbitrary precision.
  /// If the viewport center escapes quickly (`< maxIterations / 2`), probes 4 surrounding
  /// viewport points and selects the longest-escaping orbit so rebasing stays maximally accurate.
  public static func compute(
    request: ReferenceOrbitRequest,
    shouldCancel: @Sendable () -> Bool = { false },
    onProgress: (@Sendable (Double) -> Void)? = nil
  ) -> ReferenceOrbit? {
    guard
      var best = traceSingleOrbit(
        request: request,
        startReal: request.centerReal,
        startImag: request.centerImag,
        shouldCancel: shouldCancel,
        onProgress: onProgress
      )
    else {
      return nil
    }

    let target = request.maxIterations
    if !best.escaped || best.length >= max(64, target / 2) {
      return best
    }

    let bits = request.precisionBits
    let probeOffsetPx = max(1.0, min(request.viewportSize.width, request.viewportSize.height) * 0.22)
    let delta = request.scalePerPixel.multiplied(
      by: BigFloat(probeOffsetPx, precisionBits: bits),
      precisionBits: bits
    )
    let offsets: [(BigFloat, BigFloat)] = [
      (request.centerReal.adding(delta, precisionBits: bits), request.centerImag),
      (request.centerReal.subtracting(delta, precisionBits: bits), request.centerImag),
      (request.centerReal, request.centerImag.adding(delta, precisionBits: bits)),
      (request.centerReal, request.centerImag.subtracting(delta, precisionBits: bits)),
    ]

    for (probeRe, probeIm) in offsets {
      if shouldCancel() { return nil }
      guard
        let candidate = traceSingleOrbit(
          request: request,
          startReal: probeRe,
          startImag: probeIm,
          shouldCancel: shouldCancel,
          onProgress: onProgress
        )
      else {
        return nil
      }
      if (!candidate.escaped && best.escaped) || candidate.length > best.length {
        best = candidate
      }
      if !best.escaped || best.length >= (target * 3) / 4 {
        break
      }
    }

    return best
  }

  private static func traceSingleOrbit(
    request: ReferenceOrbitRequest,
    startReal: BigFloat,
    startImag: BigFloat,
    shouldCancel: @Sendable () -> Bool,
    onProgress: (@Sendable (Double) -> Void)?
  ) -> ReferenceOrbit? {
    let bits = request.precisionBits
    let maxIterations = request.maxIterations
    let refRe = startReal.withPrecision(bits: bits)
    let refIm = startImag.withPrecision(bits: bits)

    let cr: BigFloat
    let ci: BigFloat
    var zr: BigFloat
    var zi: BigFloat

    switch request.fractal {
    case .mandelbrot:
      cr = refRe
      ci = refIm
      zr = .zero
      zi = .zero
    case .julia:
      cr = request.juliaReal.withPrecision(bits: bits)
      ci = request.juliaImag.withPrecision(bits: bits)
      zr = refRe
      zi = refIm
    case .chaos:
      return nil
    }

    var points: [Float2Point] = []
    points.reserveCapacity(min(maxIterations + 1, 65_536))
    var escaped = false

    for iteration in 0..<maxIterations {
      if (iteration & 255) == 0 {
        if shouldCancel() { return nil }
        if iteration > 0 {
          onProgress?(Double(iteration) / Double(maxIterations))
        }
      }

      let zrDouble = zr.doubleValue
      let ziDouble = zi.doubleValue
      let magSq = zrDouble * zrDouble + ziDouble * ziDouble
      if !magSq.isFinite || magSq > FractalMath.escapeRadiusSquared {
        escaped = true
        break
      }

      points.append(Float2Point(x: Float(zrDouble), y: Float(ziDouble)))

      let zr2 = zr.squared(precisionBits: bits)
      let zi2 = zi.squared(precisionBits: bits)
      let twoZrZi = zr.multiplied(by: zi, precisionBits: bits).scaledByPowerOfTwo(1)

      zr = zr2.subtracting(zi2, precisionBits: bits).adding(cr, precisionBits: bits)
      zi = twoZrZi.adding(ci, precisionBits: bits)
    }

    if !escaped {
      points.append(Float2Point(x: Float(zr.doubleValue), y: Float(zi.doubleValue)))
    }
    onProgress?(1.0)

    return ReferenceOrbit(
      fractal: request.fractal,
      refReal: refRe,
      refImag: refIm,
      points: points,
      escaped: escaped,
      maxIterations: maxIterations
    )
  }
}
