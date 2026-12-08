import Foundation

extension BigFloat {
  /// Parses an arbitrary-length decimal string (including optional sign and scientific `e±exp`)
  /// into a `BigFloat` at `precisionBits` accuracy.
  public init?(decimalString text: String, precisionBits: Int = defaultPrecisionBits) {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }

    guard let parsed = Self.parseDecimalTokens(trimmed) else {
      return nil
    }
    if parsed.digits.isEmpty {
      self = .zero
      return
    }

    let workBits = max(precisionBits, Int(ceil(Double(parsed.digits.count) * 3.33))) + 128
    let baseChunk = BigFloat(1_000_000_000, precisionBits: workBits)
    var acc = BigFloat.zero

    var idx = parsed.digits.startIndex
    while idx < parsed.digits.endIndex {
      let next = parsed.digits.index(idx, offsetBy: 9, limitedBy: parsed.digits.endIndex) ?? parsed.digits.endIndex
      let slice = parsed.digits[idx..<next]
      guard let chunkVal = Int(slice) else { return nil }
      if slice.count == 9 {
        acc = acc.multiplied(by: baseChunk, precisionBits: workBits)
      } else {
        let multiplier = BigFloat(Self.smallPow10(slice.count), precisionBits: workBits)
        acc = acc.multiplied(by: multiplier, precisionBits: workBits)
      }
      if chunkVal != 0 {
        acc = acc.adding(BigFloat(chunkVal, precisionBits: workBits), precisionBits: workBits)
      }
      idx = next
    }

    if parsed.exponent10 > 0 {
      let scale = Self.powerOfTen(parsed.exponent10, precisionBits: workBits)
      acc = acc.multiplied(by: scale, precisionBits: workBits)
    } else if parsed.exponent10 < 0 {
      let scale = Self.powerOfTen(-parsed.exponent10, precisionBits: workBits)
      acc = acc.divided(by: scale, precisionBits: workBits)
    }

    let sized = acc.withPrecision(bits: precisionBits)
    self = parsed.isNegative ? sized.negated : sized
  }

  /// Formats this `BigFloat` as a signed fixed-point decimal string with `fractionalDigits` places
  /// (ideal for fractal coordinates in `[-4, +4]`).
  public func toDecimalString(fractionalDigits: Int, includePlusSign: Bool = false) -> String {
    let digits = max(0, fractionalDigits)
    let signPrefix = isNegative ? "-" : (includePlusSign ? "+" : "")
    if isZero {
      if digits == 0 { return "\(signPrefix)0" }
      return "\(signPrefix)0." + String(repeating: "0", count: digits)
    }

    // Separate integer part (fits comfortably in UInt64 for fractal coordinates; fallback for huge numbers)
    let absVal = magnitude
    if absVal.exponent >= 62 {
      return String(format: "%@%.6e", locale: Locale(identifier: "en_US_POSIX"), signPrefix, absVal.doubleValue)
    }

    let intPart: UInt64
    let fracPart: BigFloat
    if absVal.exponent < 0 {
      intPart = 0
      fracPart = absVal
    } else {
      let shiftDown = 63 - absVal.exponent
      intPart = absVal.limbs[absVal.limbs.count - 1] >> shiftDown
      fracPart = absVal.subtracting(BigFloat(Int(intPart), precisionBits: absVal.precisionBits))
    }

    if digits == 0 {
      let roundUp = !fracPart.isZero && fracPart.exponent == -1
      return "\(signPrefix)\(intPart + (roundUp ? 1 : 0))"
    }

    let workBits = max(precisionBits, Int(ceil(Double(digits + 6) * 3.33))) + 64
    let rawDigits = Self.extractFractionalDigits(from: fracPart, count: digits + 1, workBits: workBits)
    return Self.formatRoundedDecimal(rawDigits: rawDigits, digits: digits, intPart: intPart, signPrefix: signPrefix)
  }

  private static func extractFractionalDigits(from fracPart: BigFloat, count: Int, workBits: Int) -> [UInt8] {
    var rem = fracPart.withPrecision(bits: workBits)
    let tenPow9 = BigFloat(1_000_000_000, precisionBits: workBits)
    var rawDigits: [UInt8] = []
    rawDigits.reserveCapacity(count)

    while rawDigits.count < count {
      let scaled = rem.multiplied(by: tenPow9, precisionBits: workBits)
      let chunk: UInt64
      if scaled.isZero || scaled.exponent < 0 {
        chunk = 0
        rem = scaled
      } else {
        let shiftDown = 63 - scaled.exponent
        chunk = scaled.limbs[scaled.limbs.count - 1] >> shiftDown
        rem = scaled.subtracting(BigFloat(Int(chunk), precisionBits: workBits), precisionBits: workBits)
      }
      var value = chunk
      var chunkDigits = [UInt8](repeating: 0, count: 9)
      for idx in stride(from: 8, through: 0, by: -1) {
        chunkDigits[idx] = UInt8(value % 10)
        value /= 10
      }
      for digit in chunkDigits where rawDigits.count < count {
        rawDigits.append(digit)
      }
    }
    return rawDigits
  }

  private static func formatRoundedDecimal(
    rawDigits: [UInt8],
    digits: Int,
    intPart: UInt64,
    signPrefix: String
  ) -> String {
    var carry: UInt8 = rawDigits[digits] >= 5 ? 1 : 0
    var rounded = Array(rawDigits.prefix(digits))
    for idx in stride(from: digits - 1, through: 0, by: -1) where carry > 0 {
      let sum = rounded[idx] + carry
      if sum >= 10 {
        rounded[idx] = sum - 10
        carry = 1
      } else {
        rounded[idx] = sum
        carry = 0
      }
    }
    let finalInt = intPart + UInt64(carry)
    let fracString = String(rounded.map { Character(UnicodeScalar(48 + $0)) })
    return "\(signPrefix)\(finalInt).\(fracString)"
  }

  /// Computes `10^exp` for `exp >= 0` using binary exponentiation at `precisionBits`.
  public static func powerOfTen(_ exp: Int, precisionBits: Int) -> BigFloat {
    if exp <= 0 { return BigFloat(1, precisionBits: precisionBits) }
    var result = BigFloat(1, precisionBits: precisionBits)
    var base = BigFloat(10, precisionBits: precisionBits)
    var remaining = exp
    while remaining > 0 {
      if (remaining & 1) != 0 {
        result = result.multiplied(by: base, precisionBits: precisionBits)
      }
      remaining >>= 1
      if remaining > 0 {
        base = base.squared(precisionBits: precisionBits)
      }
    }
    return result
  }

  /// Creates `10^log10Value` at `precisionBits` accuracy (handling arbitrary positive or negative exponents).
  public static func powerOfTen(log10 log10Value: Double, precisionBits: Int) -> BigFloat {
    guard log10Value.isFinite else { return .zero }
    let intExp = Int(floor(log10Value))
    let frac = log10Value - Double(intExp)
    let workBits = precisionBits + 64
    let fracFactor = BigFloat(Foundation.pow(10.0, frac), precisionBits: workBits)
    if intExp == 0 {
      return fracFactor.withPrecision(bits: precisionBits)
    }
    if intExp > 0 {
      return fracFactor.multiplied(by: powerOfTen(intExp, precisionBits: workBits), precisionBits: precisionBits)
    }
    return fracFactor.divided(by: powerOfTen(-intExp, precisionBits: workBits), precisionBits: precisionBits)
  }

  private struct ParsedDecimal {
    let isNegative: Bool
    let digits: String
    let exponent10: Int
  }

  private static func parseDecimalTokens(_ text: String) -> ParsedDecimal? {
    var chars = Array(text)
    let isNegative = chars.first == "-"
    if isNegative || chars.first == "+" {
      chars.removeFirst()
    }
    guard !chars.isEmpty else { return nil }

    let expIndex = chars.firstIndex { $0 == "e" || $0 == "E" }
    let mantissaSlice = expIndex.map { chars[..<$0] } ?? chars[...]
    guard let (digits, fracCount) = parseMantissaDigits(mantissaSlice) else { return nil }

    let explicitExp: Int
    if let expPos = expIndex {
      guard let parsedExp = Int(String(chars[(expPos + 1)...])) else { return nil }
      explicitExp = parsedExp
    } else {
      explicitExp = 0
    }

    guard let start = digits.firstIndex(where: { $0 != "0" }) else {
      return ParsedDecimal(isNegative: false, digits: "", exponent10: 0)
    }
    return ParsedDecimal(isNegative: isNegative, digits: String(digits[start...]), exponent10: explicitExp - fracCount)
  }

  private static func parseMantissaDigits(_ slice: ArraySlice<Character>) -> ([Character], Int)? {
    var digits: [Character] = []
    var seenDecimal = false
    var fracCount = 0
    for ch in slice {
      if ch == "." {
        if seenDecimal { return nil }
        seenDecimal = true
      } else if ch >= "0" && ch <= "9" {
        digits.append(ch)
        if seenDecimal { fracCount += 1 }
      } else {
        return nil
      }
    }
    return digits.isEmpty ? nil : (digits, fracCount)
  }

  private static func smallPow10(_ count: Int) -> Int {
    var val = 1
    for _ in 0..<count { val *= 10 }
    return val
  }
}
