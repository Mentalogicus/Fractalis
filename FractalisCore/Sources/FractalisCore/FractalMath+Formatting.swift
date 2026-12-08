import Foundation

/// Arbitrary-precision parsed coordinates with optional zoom level for deep Copy/Paste jumps.
public struct DeepParsedCoordinates: Equatable, Sendable {
  public let real: BigFloat
  public let imag: BigFloat
  public let log10Zoom: Double?
  public let precisionBits: Int

  public init(real: BigFloat, imag: BigFloat, log10Zoom: Double?, precisionBits: Int) {
    self.real = real
    self.imag = imag
    self.log10Zoom = log10Zoom
    self.precisionBits = precisionBits
  }
}

extension FractalMath {
  private static let posixLocale = Locale(identifier: "en_US_POSIX")
  public static let maxPreviewDecimals: Int = 14

  /// Number of fractional decimal digits needed to unambiguously locate the viewport center.
  public static func requiredCoordinateDecimals(forLog10Zoom log10Zoom: Double) -> Int {
    let safeLog10 = log10Zoom.isFinite ? max(log10Zoom, 0.0) : 0.0
    return max(4, Int(floor(safeLog10)) + 4)
  }

  /// Formats zoom cleanly across arbitrary orders of magnitude:
  /// `< 100×`: `1.0×`, `42.5×`; `100× ..< 1,000,000×`: `999×`, `4,280×`, `125,000×`;
  /// `>= 1,000,000×`: `1.2e6×`, `2.9e10×`, `1.4e120×`, `3.7e1000×`.
  public static func formatZoom(log10Zoom: Double) -> String {
    let clamped = clampLog10Zoom(log10Zoom)
    if clamped >= 6.0 {
      var exponent = Int(floor(clamped))
      var mantissa = pow(10.0, clamped - Double(exponent))
      if mantissa >= 9.95 {
        mantissa = 1.0
        exponent += 1
      }
      return String(format: "%.1fe%d×", locale: posixLocale, mantissa, exponent)
    }

    let linear = pow(10.0, clamped)
    if linear < 100.0 {
      return String(format: "%.1f×", locale: posixLocale, linear)
    }
    let rounded = Int(linear.rounded())
    return "\(formatGroupedInteger(rounded))×"
  }

  public static func formatZoom(_ zoom: Double) -> String {
    formatZoom(log10Zoom: log10(clampZoom(zoom)))
  }

  /// Formats an integer with US comma grouping (e.g., `18,200`, `1,000,000`).
  public static func formatGroupedInteger(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.locale = posixLocale
    formatter.usesGroupingSeparator = true
    formatter.groupingSeparator = ","
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
  }

  /// Formats a complex-plane coordinate up to 14 decimal places (legacy Double helper).
  public static func formatCoordinate(_ value: Double, zoom: Double = 1.0) -> String {
    let digits = min(12, max(4, Int(ceil(log10(max(zoom, 1.0)))) + 3))
    let sign = value < 0 ? "-" : "+"
    let magnitude = String(format: "%.\(digits)f", locale: posixLocale, abs(value))
    return "\(sign)\(magnitude)"
  }

  /// Single-line coordinate preview for `CoordinatesCard`:
  /// shows up to 14 decimals directly, or first 14 fractional digits + `"… (<N>d)"` beyond 14 decimals.
  public static func formatCoordinatePreview(_ value: BigFloat, log10Zoom: Double) -> String {
    let decimals = requiredCoordinateDecimals(forLog10Zoom: log10Zoom)
    if decimals <= maxPreviewDecimals {
      return value.toDecimalString(fractionalDigits: decimals, includePlusSign: true)
    }
    let extended = value.toDecimalString(fractionalDigits: maxPreviewDecimals + 1, includePlusSign: true)
    let prefix = String(extended.dropLast())
    return "\(prefix)… (\(decimals)d)"
  }

  /// Full arbitrary-precision coordinate string for clipboard Copy.
  public static func formatFullCoordinate(_ value: BigFloat, log10Zoom: Double) -> String {
    let decimals = requiredCoordinateDecimals(forLog10Zoom: log10Zoom)
    return value.toDecimalString(fractionalDigits: decimals, includePlusSign: true)
  }

  /// Formats a Julia constant component: 3 decimals for slider/preset values, up to 6 decimals when higher precision.
  public static func formatJuliaParameter(_ value: Double) -> String {
    let sign = value < 0 ? "-" : "+"
    let absVal = abs(value)
    let rounded3 = (absVal * 1000.0).rounded() / 1000.0
    if abs(absVal - rounded3) < 1e-6 {
      return String(format: "%@%.3f", locale: posixLocale, sign, absVal)
    }
    var raw = String(format: "%.6f", locale: posixLocale, absVal)
    while raw.hasSuffix("0") {
      raw.removeLast()
    }
    if raw.hasSuffix(".") {
      raw.append("000")
    }
    return "\(sign)\(raw)"
  }

  /// Formats a compact complex readout for the live Julia preview header/PiP footer (e.g. `-0.745 + 0.186i`).
  public static func formatCompactComplex(real: Double, imag: Double) -> String {
    let rePrefix = real < 0 ? "-" : "+"
    let imSign = imag < 0 ? "-" : "+"
    return String(
      format: "%@%.3f %@ %.3fi",
      locale: posixLocale,
      rePrefix,
      abs(real),
      imSign,
      abs(imag)
    )
  }

  public static func formatClipboardString(viewport: ViewportState) -> String {
    let re = formatFullCoordinate(viewport.centerRealBig, log10Zoom: viewport.log10Zoom)
    let im = formatFullCoordinate(viewport.centerImagBig, log10Zoom: viewport.log10Zoom)
    let zoom = formatZoom(log10Zoom: viewport.log10Zoom)
    return "Re: \(re), Im: \(im), Zoom: \(zoom)"
  }

  private struct RawCoordinateStrings {
    let re: String
    let im: String
    let zoomLog10: Double?
  }

  /// Parses Fractalis copied format (`Re: -0.7436..., Im: +0.1318..., Zoom: 1.4e120×`),
  /// complex notation (`-0.745 + 0.186i`), or plain pairs (`-0.745, 0.186`) at full arbitrary precision.
  public static func parseDeepCoordinates(
    _ text: String,
    coordinateRange: ClosedRange<Double> = FractalMath.coordinateRange
  ) -> DeepParsedCoordinates? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    let rawStrings: RawCoordinateStrings?
    if let labelled = extractLabelledCoordinateStrings(trimmed) {
      rawStrings = labelled
    } else if let complex = extractComplexCoordinateStrings(trimmed) {
      rawStrings = RawCoordinateStrings(re: complex.re, im: complex.im, zoomLog10: nil)
    } else if let pair = extractPairCoordinateStrings(trimmed) {
      rawStrings = RawCoordinateStrings(re: pair.re, im: pair.im, zoomLog10: nil)
    } else {
      rawStrings = nil
    }

    guard let extracted = rawStrings else { return nil }

    let maxDigits = max(extracted.re.count, extracted.im.count)
    let digitBits = ((Int(ceil(Double(maxDigits) * 3.33)) + 127) / 64) * 64
    let zoomBits = extracted.zoomLog10.map { BigFloat.requiredPrecisionBits(forLog10Zoom: $0) } ?? 128
    let precisionBits = max(BigFloat.defaultPrecisionBits, max(digitBits, zoomBits))

    guard
      let parsedRe = BigFloat(decimalString: extracted.re, precisionBits: precisionBits),
      let parsedIm = BigFloat(decimalString: extracted.im, precisionBits: precisionBits)
    else {
      return nil
    }

    let clampedRe = parsedRe.clamped(to: coordinateRange, precisionBits: precisionBits)
    let clampedIm = parsedIm.clamped(to: coordinateRange, precisionBits: precisionBits)
    return DeepParsedCoordinates(
      real: clampedRe,
      imag: clampedIm,
      log10Zoom: extracted.zoomLog10,
      precisionBits: precisionBits
    )
  }

  /// Legacy convenience parser clamping parsed values to `juliaParameterRange` (`[-2.0, +2.0]`).
  public static func parseCoordinates(_ text: String) -> ComplexPoint? {
    guard let parsed = parseDeepCoordinates(text, coordinateRange: juliaParameterRange) else {
      return nil
    }
    return ComplexPoint(
      real: clampJuliaParameter(parsed.real.doubleValue),
      imag: clampJuliaParameter(parsed.imag.doubleValue)
    )
  }

  private static func extractLabelledCoordinateStrings(_ text: String) -> RawCoordinateStrings? {
    let reRegex = /(?i)Re\s*[:=]\s*([+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)/
    let imRegex = /(?i)Im\s*[:=]\s*([+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)/
    guard
      let reMatch = text.firstMatch(of: reRegex),
      let imMatch = text.firstMatch(of: imRegex)
    else {
      return nil
    }
    let zoomLog10 = extractZoomLog10(from: text)
    return RawCoordinateStrings(re: String(reMatch.output.1), im: String(imMatch.output.1), zoomLog10: zoomLog10)
  }

  private static func extractZoomLog10(from text: String) -> Double? {
    let zoomRegex = /(?i)Zoom\s*[:=]\s*([0-9,]+(?:\.\d+)?(?:[eE][+-]?\d+)?)\s*[×xX]?/
    guard let match = text.firstMatch(of: zoomRegex) else { return nil }
    let raw = String(match.output.1).replacingOccurrences(of: ",", with: "")
    return parseZoomLog10(raw)
  }

  private static func parseZoomLog10(_ raw: String) -> Double? {
    let parts = raw.split(whereSeparator: { $0 == "e" || $0 == "E" })
    if parts.count == 2 {
      guard let mantissa = Double(parts[0]), mantissa > 0, mantissa.isFinite, let exp = Int(parts[1]) else {
        return nil
      }
      return clampLog10Zoom(log10(mantissa) + Double(exp))
    }
    if parts.count == 1 {
      guard let linear = Double(raw), linear > 0, linear.isFinite else {
        return nil
      }
      return clampLog10Zoom(log10(linear))
    }
    return nil
  }

  private static func extractComplexCoordinateStrings(_ text: String) -> (re: String, im: String)? {
    let complexRegex = /^([+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\s*([+-])\s*(\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\s*[iI]$/
    guard let match = text.firstMatch(of: complexRegex) else { return nil }
    return (String(match.output.1), "\(match.output.2)\(match.output.3)")
  }

  private static func extractPairCoordinateStrings(_ text: String) -> (re: String, im: String)? {
    let pairRegex = /^([+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)\s*[,\s]\s*([+-]?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)[iI]?$/
    guard let match = text.firstMatch(of: pairRegex) else { return nil }
    return (String(match.output.1), String(match.output.2))
  }
}
