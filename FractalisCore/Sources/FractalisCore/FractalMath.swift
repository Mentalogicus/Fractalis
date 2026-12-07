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

public struct RGBColor: Equatable, Sendable {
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
  public static let maxZoom: Double = 1e12
  public static let defaultComplexSpan: Double = 3.0
  public static let escapeRadiusSquared: Double = 16.0
  public static let maxHistoryEntries: Int = 20
  public static let coordinateRange: ClosedRange<Double> = -4.0...4.0
  public static let juliaParameterRange: ClosedRange<Double> = -2.0...2.0
  public static let manualIterationsRange: ClosedRange<Int> = 50...5000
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

  public static func clampZoom(_ zoom: Double) -> Double {
    guard zoom.isFinite else { return 1.0 }
    return min(maxZoom, max(minZoom, zoom))
  }

  public static func clampManualIterations(_ value: Int) -> Int {
    let clamped = min(manualIterationsRange.upperBound, max(manualIterationsRange.lowerBound, value))
    return clamped
  }

  public static func clampJuliaParameter(_ value: Double) -> Double {
    guard value.isFinite else { return 0.0 }
    return min(juliaParameterRange.upperBound, max(juliaParameterRange.lowerBound, value))
  }

  /// Auto iterations formula: `clamp(round(200 + 180 * log10(max(zoom, 1.0))), 200, 5000)`.
  public static func computeAutoIterations(zoom: Double) -> Int {
    let safeZoom = max(zoom.isFinite ? zoom : 1.0, 1.0)
    let raw = Int((200.0 + 180.0 * log10(safeZoom)).rounded())
    return min(5000, max(200, raw))
  }

  /// Complex-plane units per point/pixel, preserving 1:1 aspect ratio so the shortest axis
  /// spans `3.0` units at `zoom == 1.0`.
  public static func unitsPerPoint(viewportSize: Size2D, zoom: Double) -> Double {
    let minAxis = max(min(viewportSize.width, viewportSize.height), 1.0)
    return defaultComplexSpan / (clampZoom(zoom) * minAxis)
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

  public static func pannedViewport(
    from viewport: ViewportState,
    deltaX: Double,
    deltaY: Double,
    viewportSize: Size2D
  ) -> ViewportState {
    let scale = unitsPerPoint(viewportSize: viewportSize, zoom: viewport.zoom)
    let nextReal = viewport.centerReal.adding(-deltaX * scale).clamped(to: coordinateRange)
    let nextImag = viewport.centerImag.adding(deltaY * scale).clamped(to: coordinateRange)
    return ViewportState(centerReal: nextReal, centerImag: nextImag, zoom: viewport.zoom)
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

    let requestedZoom = viewport.zoom * factor
    let hitMaxLimit = requestedZoom > maxZoom || (viewport.zoom >= maxZoom && factor > 1.0)
    let targetZoom = clampZoom(requestedZoom)

    if abs(targetZoom - viewport.zoom) < 1e-12 {
      return (viewport, hitMaxLimit)
    }

    let before = screenToComplex(point: anchor, viewportSize: viewportSize, viewport: viewport)
    let intermediate = ViewportState(
      centerReal: viewport.centerReal,
      centerImag: viewport.centerImag,
      zoom: targetZoom
    )
    let after = screenToComplex(point: anchor, viewportSize: viewportSize, viewport: intermediate)

    let nextReal = viewport.centerReal.adding(before.real - after.real).clamped(to: coordinateRange)
    let nextImag = viewport.centerImag.adding(before.imag - after.imag).clamped(to: coordinateRange)
    let updated = ViewportState(centerReal: nextReal, centerImag: nextImag, zoom: targetZoom)
    return (updated, hitMaxLimit)
  }

  /// Formats zoom as `1.0×` / `4,280×` below `100,000×`, and scientific notation (`1.4e9×`) from `100,000×` upward.
  public static func formatZoom(_ zoom: Double) -> String {
    let clamped = clampZoom(zoom)
    if clamped >= 100_000.0 {
      let exponent = Int(floor(log10(clamped)))
      let mantissa = clamped / pow(10.0, Double(exponent))
      return String(format: "%.1fe%d×", locale: Locale(identifier: "en_US_POSIX"), mantissa, exponent)
    }
    if clamped < 100.0 {
      return String(format: "%.1f×", locale: Locale(identifier: "en_US_POSIX"), clamped)
    }
    let rounded = Int(clamped.rounded())
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.usesGroupingSeparator = true
    formatter.groupingSeparator = ","
    let formatted = formatter.string(from: NSNumber(value: rounded)) ?? "\(rounded)"
    return "\(formatted)×"
  }

  /// Formats a complex-plane coordinate up to 12 decimal places, scaling precision with zoom.
  public static func formatCoordinate(_ value: Double, zoom: Double = 1.0) -> String {
    let digits = min(12, max(4, Int(ceil(log10(max(zoom, 1.0)))) + 3))
    let sign = value < 0 ? "-" : "+"
    let magnitude = String(format: "%.\(digits)f", locale: Locale(identifier: "en_US_POSIX"), abs(value))
    return "\(sign)\(magnitude)"
  }

  /// Formats a Julia constant component: 3 decimals for slider/preset values, up to 6 decimals when higher precision.
  public static func formatJuliaParameter(_ value: Double) -> String {
    let sign = value < 0 ? "-" : "+"
    let absVal = abs(value)
    let rounded3 = (absVal * 1000.0).rounded() / 1000.0
    if abs(absVal - rounded3) < 1e-6 {
      return String(format: "%@%.3f", locale: Locale(identifier: "en_US_POSIX"), sign, absVal)
    }
    var raw = String(format: "%.6f", locale: Locale(identifier: "en_US_POSIX"), absVal)
    while raw.hasSuffix("0") {
      raw.removeLast()
    }
    if raw.hasSuffix(".") {
      raw.append("000")
    }
    return "\(sign)\(raw)"
  }

  public static func formatClipboardString(viewport: ViewportState) -> String {
    let re = formatCoordinate(viewport.centerReal.doubleValue, zoom: viewport.zoom)
    let im = formatCoordinate(viewport.centerImag.doubleValue, zoom: viewport.zoom)
    let zoom = formatZoom(viewport.zoom)
    return "Re: \(re), Im: \(im), Zoom: \(zoom)"
  }

  /// Parses Fractalis copied format (`Re: -0.7436, Im: +0.1318, Zoom: 4,280×`),
  /// complex notation (`-0.745 + 0.186i`), or plain pairs (`-0.745, 0.186`).
  /// Clamps parsed values to `[-2.0, +2.0]`.
  public static func parseCoordinates(_ text: String) -> ComplexPoint? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    // 1. Fractalis labelled format: Re: <val>, Im: <val>
    if let labelled = parseLabelledCoordinates(trimmed) {
      return ComplexPoint(
        real: clampJuliaParameter(labelled.real),
        imag: clampJuliaParameter(labelled.imag)
      )
    }

    // 2. Complex notation: -0.745 + 0.186i or -0.745-0.186i
    let complexRegex = /^([+-]?\d+(?:\.\d+)?)\s*([+-])\s*(\d+(?:\.\d+)?)\s*[iI]$/
    if let match = trimmed.firstMatch(of: complexRegex) {
      let realPart = Double(match.output.1)
      let imagPart = Double("\(match.output.2)\(match.output.3)")
      if let re = realPart, let im = imagPart {
        return ComplexPoint(real: clampJuliaParameter(re), imag: clampJuliaParameter(im))
      }
    }

    // 3. Plain pair separated by comma or whitespace
    let pairRegex = /^([+-]?\d+(?:\.\d+)?)\s*[,\s]\s*([+-]?\d+(?:\.\d+)?)[iI]?$/
    if let match = trimmed.firstMatch(of: pairRegex) {
      if let re = Double(match.output.1), let im = Double(match.output.2) {
        return ComplexPoint(real: clampJuliaParameter(re), imag: clampJuliaParameter(im))
      }
    }

    return nil
  }

  private static func parseLabelledCoordinates(_ text: String) -> ComplexPoint? {
    let reRegex = /(?i)Re\s*[:=]\s*([+-]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)/
    let imRegex = /(?i)Im\s*[:=]\s*([+-]?\d+(?:\.\d+)?(?:e[+-]?\d+)?)/
    guard
      let reMatch = text.firstMatch(of: reRegex),
      let imMatch = text.firstMatch(of: imRegex),
      let re = Double(reMatch.output.1),
      let im = Double(imMatch.output.1)
    else {
      return nil
    }
    return ComplexPoint(real: re, imag: im)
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
