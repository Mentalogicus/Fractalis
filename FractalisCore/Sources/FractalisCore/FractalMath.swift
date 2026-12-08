import Foundation

public struct Point2D: Equatable, Sendable {
  public var x: Double
  public var y: Double

  public init(x: Double, y: Double) {
    self.x = x
    self.y = y
  }
}

public struct Size2D: Equatable, Sendable {
  public var width: Double
  public var height: Double

  public init(width: Double, height: Double) {
    self.width = width
    self.height = height
  }
}

public struct ComplexPoint: Equatable, Sendable {
  public var real: Double
  public var imag: Double

  public init(real: Double, imag: Double) {
    self.real = real
    self.imag = imag
  }
}

public struct ComplexBigPoint: Equatable, Sendable {
  public var real: BigFloat
  public var imag: BigFloat

  public init(real: BigFloat, imag: BigFloat) {
    self.real = real
    self.imag = imag
  }
}

public struct RGBColor: Hashable, Sendable {
  public var r: Double
  public var g: Double
  public var b: Double

  public init(r: Double, g: Double, b: Double) {
    self.r = r
    self.g = g
    self.b = b
  }
}

public enum FractalMath {
  public static let minZoom: Double = 0.25
  public static let minLog10Zoom: Double = Foundation.log10(0.25)
  public static let deepZoomThresholdLog10: Double = 11.0
  public static let scaledPerturbationThresholdLog10: Double = 30.0
  public static let defaultComplexSpan: Double = 3.0
  public static let escapeRadiusSquared: Double = 16.0
  public static let maxHistoryEntries: Int = 20
  public static let coordinateRange: ClosedRange<Double> = -4.0...4.0
  public static let juliaParameterRange: ClosedRange<Double> = -2.0...2.0
  public static let maxAutoIterations: Int = 500_000
  public static let manualIterationsRange: ClosedRange<Int> = 50...1_000_000
  public static let manualIterationsStep: Int = 10

  /// Interior deep-space black (`#06040D`)
  public static let interiorColor = RGBColor(r: 6.0 / 255.0, g: 4.0 / 255.0, b: 13.0 / 255.0)

  private static let nebulaStops: [(t: Double, color: RGBColor)] = [
    (0.00, RGBColor(r: 11.0 / 255.0, g: 9.0 / 255.0, b: 21.0 / 255.0)),  // #0B0915
    (0.24, RGBColor(r: 61.0 / 255.0, g: 30.0 / 255.0, b: 122.0 / 255.0)),  // #3D1E7A
    (0.50, RGBColor(r: 139.0 / 255.0, g: 92.0 / 255.0, b: 246.0 / 255.0)),  // #8B5CF6
    (0.74, RGBColor(r: 56.0 / 255.0, g: 189.0 / 255.0, b: 248.0 / 255.0)),  // #38BDF8
    (0.90, RGBColor(r: 245.0 / 255.0, g: 233.0 / 255.0, b: 255.0 / 255.0)),  // #F5E9FF
    (1.00, RGBColor(r: 11.0 / 255.0, g: 9.0 / 255.0, b: 21.0 / 255.0)),  // #0B0915 wrap
  ]

  public static func clampLog10Zoom(_ log10Zoom: Double) -> Double {
    guard log10Zoom.isFinite else { return 0.0 }
    return max(minLog10Zoom, log10Zoom)
  }

  public static func clampZoom(_ zoom: Double) -> Double {
    guard zoom.isFinite, zoom > 0 else { return 1.0 }
    return max(minZoom, zoom)
  }

  public static func clampManualIterations(_ value: Int) -> Int {
    min(manualIterationsRange.upperBound, max(manualIterationsRange.lowerBound, value))
  }

  /// Snaps manual iteration values cleanly across the logarithmic range `50 ... 1,000,000`.
  public static func snapManualIterations(_ value: Int) -> Int {
    let clamped = clampManualIterations(value)
    let step: Int
    if clamped < 1_000 {
      step = 10
    } else if clamped < 10_000 {
      step = 50
    } else if clamped < 100_000 {
      step = 500
    } else {
      step = 5_000
    }
    let snapped = ((clamped + step / 2) / step) * step
    return clampManualIterations(snapped)
  }

  public static func clampJuliaParameter(_ value: Double) -> Double {
    guard value.isFinite else { return 0.0 }
    return min(juliaParameterRange.upperBound, max(juliaParameterRange.lowerBound, value))
  }

  /// Auto iterations formula: `clamp(round(200 + 180 * max(log10Zoom, 0)), 200, 500_000)`.
  public static func computeAutoIterations(log10Zoom: Double) -> Int {
    let safeLog10 = log10Zoom.isFinite ? max(log10Zoom, 0.0) : 0.0
    let raw = 200.0 + 180.0 * safeLog10
    if raw >= Double(maxAutoIterations) {
      return maxAutoIterations
    }
    return min(maxAutoIterations, max(200, Int(raw.rounded())))
  }

  public static func computeAutoIterations(zoom: Double) -> Int {
    guard zoom.isFinite, zoom > 1.0 else { return 200 }
    return computeAutoIterations(log10Zoom: log10(zoom))
  }

  /// Complex-plane units per point/pixel for shallow zooms (`< 1e308`).
  public static func unitsPerPoint(viewportSize: Size2D, zoom: Double) -> Double {
    let minAxis = max(min(viewportSize.width, viewportSize.height), 1.0)
    return defaultComplexSpan / (clampZoom(zoom) * minAxis)
  }

  /// Extended-exponent complex-plane units per point/pixel that never underflows at arbitrary depth.
  public static func unitsPerPointFloatExp(viewportSize: Size2D, log10Zoom: Double) -> FloatExp {
    let minAxis = max(min(viewportSize.width, viewportSize.height), 1.0)
    let base = FloatExp(defaultComplexSpan / minAxis)
    return base * FloatExp.powerOfTen(-clampLog10Zoom(log10Zoom))
  }

  /// Arbitrary-precision complex-plane units per point/pixel.
  public static func unitsPerPointBigFloat(
    viewportSize: Size2D,
    log10Zoom: Double,
    precisionBits: Int
  ) -> BigFloat {
    let minAxis = max(min(viewportSize.width, viewportSize.height), 1.0)
    let clamped = clampLog10Zoom(log10Zoom)
    let workBits = precisionBits + 64
    let base = BigFloat(defaultComplexSpan / minAxis, precisionBits: workBits)
    let powScale = BigFloat.powerOfTen(log10: -clamped, precisionBits: workBits)
    return base.multiplied(by: powScale, precisionBits: precisionBits)
  }

  public static func screenToComplex(
    point: Point2D,
    viewportSize: Size2D,
    viewport: ViewportState
  ) -> ComplexPoint {
    let scale = unitsPerPoint(viewportSize: viewportSize, zoom: viewport.zoom)
    let real = viewport.centerReal.doubleValue + (point.x - viewportSize.width * 0.5) * scale
    let imag = viewport.centerImag.doubleValue - (point.y - viewportSize.height * 0.5) * scale
    return ComplexPoint(real: real, imag: imag)
  }

  /// Converts a screen-space point into full arbitrary-precision complex coordinates.
  public static func screenToComplexBigFloat(
    point: Point2D,
    viewportSize: Size2D,
    viewport: ViewportState
  ) -> ComplexBigPoint {
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: viewport.log10Zoom)
    let scale = unitsPerPointBigFloat(
      viewportSize: viewportSize,
      log10Zoom: viewport.log10Zoom,
      precisionBits: bits
    )
    let dx = BigFloat(point.x - viewportSize.width * 0.5, precisionBits: bits)
    let dy = BigFloat(viewportSize.height * 0.5 - point.y, precisionBits: bits)
    let real = viewport.centerRealBig
      .adding(dx.multiplied(by: scale, precisionBits: bits), precisionBits: bits)
      .clamped(to: coordinateRange, precisionBits: bits)
    let imag = viewport.centerImagBig
      .adding(dy.multiplied(by: scale, precisionBits: bits), precisionBits: bits)
      .clamped(to: coordinateRange, precisionBits: bits)
    return ComplexBigPoint(real: real, imag: imag)
  }

  /// Projects an arbitrary-precision complex coordinate back into Mandelbrot screen coordinates,
  /// working accurately even at `1e1000x` zoom without underflowing IEEE-754 `Double`.
  public static func complexToScreenPoint(
    point: ComplexBigPoint,
    viewportSize: Size2D,
    viewport: ViewportState
  ) -> Point2D {
    let bits = max(
      BigFloat.requiredPrecisionBits(forLog10Zoom: viewport.log10Zoom),
      max(point.real.precisionBits, point.imag.precisionBits)
    )
    let scaleExp = unitsPerPointFloatExp(viewportSize: viewportSize, log10Zoom: viewport.log10Zoom)
    guard scaleExp.mantissa > 0 else {
      return Point2D(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5)
    }
    let deltaRe = point.real.subtracting(viewport.centerRealBig, precisionBits: bits).floatExpValue
    let deltaIm = point.imag.subtracting(viewport.centerImagBig, precisionBits: bits).floatExpValue
    let dx = (deltaRe / scaleExp).doubleValue
    let dy = (deltaIm / scaleExp).doubleValue
    return Point2D(x: viewportSize.width * 0.5 + dx, y: viewportSize.height * 0.5 - dy)
  }

  /// Keeps a linked crosshair point gently inside the visible inset rectangle after a pan or zoom.
  public static func clampedLinkedPoint(
    _ point: ComplexBigPoint,
    viewportSize: Size2D,
    viewport: ViewportState,
    inset: Double = 28.0
  ) -> (point: ComplexBigPoint, wasClamped: Bool) {
    guard viewportSize.width > inset * 2.0, viewportSize.height > inset * 2.0 else {
      return (point, false)
    }
    let screen = complexToScreenPoint(point: point, viewportSize: viewportSize, viewport: viewport)
    let minX = inset
    let maxX = viewportSize.width - inset
    let minY = inset
    let maxY = viewportSize.height - inset

    let clampedX: Double
    let clampedY: Double
    if !screen.x.isFinite || !screen.y.isFinite {
      clampedX = viewportSize.width * 0.5
      clampedY = viewportSize.height * 0.5
    } else {
      clampedX = min(maxX, max(minX, screen.x))
      clampedY = min(maxY, max(minY, screen.y))
    }

    if abs(clampedX - screen.x) < 1e-6 && abs(clampedY - screen.y) < 1e-6 {
      return (point, false)
    }
    let updated = screenToComplexBigFloat(
      point: Point2D(x: clampedX, y: clampedY),
      viewportSize: viewportSize,
      viewport: viewport
    )
    return (updated, true)
  }

  public static func pannedViewport(
    from viewport: ViewportState,
    deltaX: Double,
    deltaY: Double,
    viewportSize: Size2D
  ) -> ViewportState {
    let precision = BigFloat.requiredPrecisionBits(forLog10Zoom: viewport.log10Zoom)
    let scale = unitsPerPointBigFloat(
      viewportSize: viewportSize,
      log10Zoom: viewport.log10Zoom,
      precisionBits: precision
    )
    let shiftRe = scale.multiplied(by: BigFloat(-deltaX, precisionBits: precision), precisionBits: precision)
    let shiftIm = scale.multiplied(by: BigFloat(deltaY, precisionBits: precision), precisionBits: precision)
    let nextReal = viewport.centerRealBig.adding(shiftRe, precisionBits: precision)
      .clamped(to: coordinateRange, precisionBits: precision)
    let nextImag = viewport.centerImagBig.adding(shiftIm, precisionBits: precision)
      .clamped(to: coordinateRange, precisionBits: precision)
    return ViewportState(centerRealBig: nextReal, centerImagBig: nextImag, log10Zoom: viewport.log10Zoom)
  }

  public static func zoomedViewport(
    from viewport: ViewportState,
    factor: Double,
    anchor: Point2D,
    viewportSize: Size2D
  ) -> (viewport: ViewportState, hitMaxZoomLimit: Bool) {
    guard factor.isFinite, factor > 0 else {
      return (viewport, false)
    }

    let targetLog10 = clampLog10Zoom(viewport.log10Zoom + log10(factor))
    if abs(targetLog10 - viewport.log10Zoom) < 1e-12 {
      return (viewport, false)
    }

    let precision = BigFloat.requiredPrecisionBits(forLog10Zoom: max(viewport.log10Zoom, targetLog10))
    let scaleBefore = unitsPerPointBigFloat(
      viewportSize: viewportSize,
      log10Zoom: viewport.log10Zoom,
      precisionBits: precision
    )
    let scaleAfter = unitsPerPointBigFloat(
      viewportSize: viewportSize,
      log10Zoom: targetLog10,
      precisionBits: precision
    )
    let scaleDiff = scaleBefore.subtracting(scaleAfter, precisionBits: precision)
    let dx = BigFloat(anchor.x - viewportSize.width * 0.5, precisionBits: precision)
    let dy = BigFloat(-(anchor.y - viewportSize.height * 0.5), precisionBits: precision)

    let nextReal = viewport.centerRealBig
      .adding(dx.multiplied(by: scaleDiff, precisionBits: precision), precisionBits: precision)
      .clamped(to: coordinateRange, precisionBits: precision)
    let nextImag = viewport.centerImagBig
      .adding(dy.multiplied(by: scaleDiff, precisionBits: precision), precisionBits: precision)
      .clamped(to: coordinateRange, precisionBits: precision)

    let updated = ViewportState(centerRealBig: nextReal, centerImagBig: nextImag, log10Zoom: targetLog10)
    return (updated, false)
  }

  /// Computes the Chaos Game world-space center and units-per-point for the active preset and viewport.
  public static func chaosWorldTransform(
    preset: ChaosPreset,
    viewport: ViewportState,
    viewportSize: Size2D
  ) -> (center: Point2D, unitsPerPoint: Double) {
    let minAxis = max(min(viewportSize.width, viewportSize.height), 1.0)
    let spanRatio = preset.defaultSpan / defaultComplexSpan
    let centerX = preset.defaultCenterX + viewport.centerReal.doubleValue * spanRatio
    let centerY = preset.defaultCenterY + viewport.centerImag.doubleValue * spanRatio
    let zoom = min(ChaosSettings.maxZoom, max(minZoom, viewport.zoom))
    let unitsPerPt = preset.defaultSpan / (zoom * minAxis)
    return (Point2D(x: centerX, y: centerY), unitsPerPt)
  }

  public static func chaosWorldToScreen(
    worldPoint: Point2D,
    preset: ChaosPreset,
    viewport: ViewportState,
    viewportSize: Size2D
  ) -> Point2D {
    let (center, scale) = chaosWorldTransform(preset: preset, viewport: viewport, viewportSize: viewportSize)
    let safeScale = max(scale, 1e-12)
    return Point2D(
      x: viewportSize.width * 0.5 + (worldPoint.x - center.x) / safeScale,
      y: viewportSize.height * 0.5 - (worldPoint.y - center.y) / safeScale
    )
  }

  public static func chaosScreenToWorld(
    screenPoint: Point2D,
    preset: ChaosPreset,
    viewport: ViewportState,
    viewportSize: Size2D
  ) -> Point2D {
    let (center, scale) = chaosWorldTransform(preset: preset, viewport: viewport, viewportSize: viewportSize)
    return Point2D(
      x: center.x + (screenPoint.x - viewportSize.width * 0.5) * scale,
      y: center.y + (viewportSize.height * 0.5 - screenPoint.y) * scale
    )
  }

  /// Reference smooth escape-time evaluator returning `nil` for interior points or smooth `nu` for escaped points.
  public static func evaluateEscapeTime(
    fractal: FractalKind,
    real: Double,
    imag: Double,
    juliaReal: Double = JuliaPreset.defaultPreset.real,
    juliaImag: Double = JuliaPreset.defaultPreset.imag,
    maxIterations: Int
  ) -> Double? {
    var zr = fractal == .julia ? real : 0.0
    var zi = fractal == .julia ? imag : 0.0
    let cr = fractal == .julia ? juliaReal : real
    let ci = fractal == .julia ? juliaImag : imag

    var zr2 = zr * zr
    var zi2 = zi * zi

    for n in 0..<maxIterations {
      if zr2 + zi2 > escapeRadiusSquared {
        let mod = sqrt(zr2 + zi2)
        let logZn = log2(max(mod, 1.000_001))
        let nu = Double(n) + 1.0 - log2(max(logZn, 1e-6))
        return max(0.0, nu)
      }
      zi = 2.0 * zr * zi + ci
      zr = zr2 - zi2 + cr
      zr2 = zr * zr
      zi2 = zi * zi
    }
    return nil
  }

  /// Samples the built-in smooth cosmic Nebula gradient for a smooth iteration value `nu`.
  public static func nebulaColor(smoothIteration nu: Double?) -> RGBColor {
    guard let nu else { return interiorColor }
    let t = (nu * 0.032).truncatingRemainder(dividingBy: 1.0)
    let normalized = t < 0 ? t + 1.0 : t

    for idx in 0..<(nebulaStops.count - 1) {
      let start = nebulaStops[idx]
      let end = nebulaStops[idx + 1]
      if normalized >= start.t && normalized <= end.t {
        let localT = (normalized - start.t) / max(end.t - start.t, 1e-6)
        let mu = (1.0 - cos(localT * .pi)) * 0.5
        return RGBColor(
          r: start.color.r * (1.0 - mu) + end.color.r * mu,
          g: start.color.g * (1.0 - mu) + end.color.g * mu,
          b: start.color.b * (1.0 - mu) + end.color.b * mu
        )
      }
    }
    return nebulaStops[0].color
  }
}
