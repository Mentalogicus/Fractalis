import Foundation

/// Arbitrary-precision signed binary floating-point number backed by normalized little-endian `UInt64` limbs.
///
/// When non-zero, `limbs[limbs.count - 1]` always has bit 63 set (`>= 2^63`), representing:
/// `value = (isNegative ? -1 : 1) * (sum_i limbs[i] * 2^(64*i)) * 2^(exponent - (64 * limbs.count - 1))`.
/// Zero is represented uniquely by `limbs.isEmpty`, `isNegative == false`, `exponent == 0`.
public struct BigFloat: Hashable, Sendable {
  public let isNegative: Bool
  public let exponent: Int
  public let limbs: [UInt64]

  public static let zero = BigFloat(isNegative: false, exponent: 0, limbs: [])

  public static let defaultPrecisionBits = 128

  public static func wordCount(for precisionBits: Int) -> Int {
    max(2, (max(64, precisionBits) + 63) / 64)
  }

  /// Dynamic precision required to represent coordinates accurately at a given `log10Zoom`.
  public static func requiredPrecisionBits(forLog10Zoom log10Zoom: Double) -> Int {
    let safeLog = log10Zoom.isFinite ? max(0.0, log10Zoom) : 0.0
    let rawBits = Int(ceil(safeLog * 3.3219280948873626)) + 64
    let words = wordCount(for: max(defaultPrecisionBits, rawBits))
    return words * 64
  }

  public var isZero: Bool {
    limbs.isEmpty
  }

  public var precisionBits: Int {
    max(Self.defaultPrecisionBits, limbs.count * 64)
  }

  init(isNegative: Bool, exponent: Int, limbs: [UInt64]) {
    if limbs.isEmpty {
      self.isNegative = false
      self.exponent = 0
      self.limbs = []
    } else {
      self.isNegative = isNegative
      self.exponent = exponent
      self.limbs = limbs
    }
  }

  public init(_ value: Double, precisionBits: Int = defaultPrecisionBits) {
    if value == 0.0 || !value.isFinite {
      self = .zero
      return
    }
    let negative = value < 0.0
    var absVal = abs(value)
    var expAdjust = 0
    if absVal.isSubnormal {
      absVal *= Foundation.pow(2.0, 64.0)
      expAdjust = -64
    }
    let words = Self.wordCount(for: precisionBits)
    var storage = [UInt64](repeating: 0, count: words)
    storage[words - 1] = (UInt64(1) << 63) | (absVal.significandBitPattern << 11)
    self.init(isNegative: negative, exponent: absVal.exponent + expAdjust, limbs: storage)
  }

  public init(_ value: Int, precisionBits: Int = defaultPrecisionBits) {
    if value == 0 {
      self = .zero
      return
    }
    let negative = value < 0
    let mag: UInt64 = negative ? UInt64(bitPattern: 0 &- Int64(value)) : UInt64(value)
    let leadingZeros = mag.leadingZeroBitCount
    let words = Self.wordCount(for: precisionBits)
    var storage = [UInt64](repeating: 0, count: words)
    storage[words - 1] = mag << leadingZeros
    self.init(isNegative: negative, exponent: 63 - leadingZeros, limbs: storage)
  }

  public var doubleValue: Double {
    guard let top = limbs.last else { return 0.0 }
    if exponent > 1023 { return isNegative ? -.infinity : .infinity }
    if exponent < -1074 { return 0.0 }
    var bits53 = top >> 11
    let roundBit = (top >> 10) & 1
    let lowBits = top & ((1 << 10) - 1)
    let hasLowerLimbs = limbs.count > 1 && limbs[0..<(limbs.count - 1)].contains { $0 != 0 }
    if roundBit != 0 && (lowBits != 0 || hasLowerLimbs || (bits53 & 1) != 0) {
      bits53 += 1
    }
    let sig53 = Double(bits53) * 2.220446049250313e-16  // 2^-52
    let mag = Foundation.ldexp(sig53, Int32(exponent))
    return isNegative ? -mag : mag
  }

  /// Exact extended-exponent conversion that never underflows at extreme zoom depths.
  public var floatExpValue: FloatExp {
    guard let top = limbs.last else { return .zero }
    var bits24 = top >> 40
    let roundBit = (top >> 39) & 1
    let lowBits = top & ((1 << 39) - 1)
    if roundBit != 0 && (lowBits != 0 || (bits24 & 1) != 0) {
      bits24 += 1
    }
    let mantissa = Float(bits24) * Float(1.1920928955078125e-7)  // 2^-23
    let signed = isNegative ? -mantissa : mantissa
    return FloatExp(mantissa: signed, exponent: Int32(clamping: exponent))
  }

  public var negated: BigFloat {
    isZero ? .zero : BigFloat(isNegative: !isNegative, exponent: exponent, limbs: limbs)
  }

  public var magnitude: BigFloat {
    isZero ? .zero : BigFloat(isNegative: false, exponent: exponent, limbs: limbs)
  }

  /// Exact multiplication by `2^delta` in O(1) time.
  public func scaledByPowerOfTwo(_ delta: Int) -> BigFloat {
    isZero ? .zero : BigFloat(isNegative: isNegative, exponent: exponent + delta, limbs: limbs)
  }

  /// Exact `DoubleFloat` (`hi + lo`, ~106 bits) projection for fast shallow GPU double-float shaders.
  public var doubleFloatValue: DoubleFloat {
    guard !isZero else { return .zero }
    let hi = doubleValue
    let lo = subtracting(BigFloat(hi, precisionBits: max(128, precisionBits)), precisionBits: 128).doubleValue
    return DoubleFloat(hi: hi, lo: lo)
  }

  /// Creates a `BigFloat` from a `DoubleFloat` preserving all ~106 bits of `hi + lo`.
  public init(_ doubleFloat: DoubleFloat, precisionBits: Int = defaultPrecisionBits) {
    let bits = max(128, precisionBits)
    self = BigFloat(doubleFloat.hi, precisionBits: bits).adding(
      BigFloat(doubleFloat.lo, precisionBits: bits),
      precisionBits: bits
    )
  }

  /// Resizes precision (padding low limbs with zeros or rounding low limbs to nearest).
  public func withPrecision(bits: Int) -> BigFloat {
    guard !isZero else { return .zero }
    let targetWords = Self.wordCount(for: bits)
    if targetWords == limbs.count { return self }
    var out = [UInt64](repeating: 0, count: targetWords)
    var nextExponent = exponent
    if targetWords > limbs.count {
      let offset = targetWords - limbs.count
      for idx in 0..<limbs.count {
        out[offset + idx] = limbs[idx]
      }
    } else {
      let offset = limbs.count - targetWords
      for idx in 0..<targetWords {
        out[idx] = limbs[offset + idx]
      }
      // Round half-up using the MSB of the highest dropped limb.
      if (limbs[offset - 1] & (1 << 63)) != 0 {
        var carry: UInt64 = 1
        for idx in 0..<targetWords where carry != 0 {
          let (sum, overflow) = out[idx].addingReportingOverflow(carry)
          out[idx] = sum
          carry = overflow ? 1 : 0
        }
        if carry != 0 {
          out = [UInt64](repeating: 0, count: targetWords)
          out[targetWords - 1] = 1 << 63
          nextExponent += 1
        }
      }
    }
    return BigFloat(isNegative: isNegative, exponent: nextExponent, limbs: out)
  }

  public func clamped(to range: ClosedRange<Double>, precisionBits: Int? = nil) -> BigFloat {
    let bits = precisionBits ?? self.precisionBits
    let low = BigFloat(range.lowerBound, precisionBits: bits)
    if self < low { return low }
    let high = BigFloat(range.upperBound, precisionBits: bits)
    if self > high { return high }
    return self
  }

  public func adding(_ other: BigFloat, precisionBits: Int? = nil) -> BigFloat {
    let bits = precisionBits ?? max(self.precisionBits, other.precisionBits)
    if isZero { return other.withPrecision(bits: bits) }
    if other.isZero { return self.withPrecision(bits: bits) }
    let words = Self.wordCount(for: bits)

    if isNegative == other.isNegative {
      return Self.addSameSign(self, other, isNegative: isNegative, words: words)
    }

    let cmp = Self.compareMagnitude(self, other)
    if cmp == 0 { return .zero }
    if cmp > 0 {
      return Self.subtractMagnitudes(larger: self, smaller: other, isNegative: isNegative, words: words)
    }
    return Self.subtractMagnitudes(larger: other, smaller: self, isNegative: other.isNegative, words: words)
  }

  public func subtracting(_ other: BigFloat, precisionBits: Int? = nil) -> BigFloat {
    adding(other.negated, precisionBits: precisionBits)
  }

  public func multiplied(by other: BigFloat, precisionBits: Int? = nil) -> BigFloat {
    if isZero || other.isZero { return .zero }
    let bits = precisionBits ?? max(self.precisionBits, other.precisionBits)
    let words = Self.wordCount(for: bits)

    // Keep at most `words + 1` top limbs from each factor for bounded O(w^2) speed.
    let aLimbs = Self.topLimbs(of: limbs, maxCount: words + 1)
    let bLimbs = Self.topLimbs(of: other.limbs, maxCount: words + 1)
    let aCount = aLimbs.count
    let bCount = bLimbs.count
    var prod = [UInt64](repeating: 0, count: aCount + bCount)

    for row in 0..<aCount {
      let ai = aLimbs[row]
      if ai == 0 { continue }
      var carry: UInt64 = 0
      for col in 0..<bCount {
        let (hi, lo) = ai.multipliedFullWidth(by: bLimbs[col])
        let (s1, c1) = prod[row + col].addingReportingOverflow(lo)
        let (s2, c2) = s1.addingReportingOverflow(carry)
        prod[row + col] = s2
        carry = hi &+ (c1 ? 1 : 0) &+ (c2 ? 1 : 0)
      }
      var idx = row + bCount
      while carry != 0 && idx < prod.count {
        let (sum, ovf) = prod[idx].addingReportingOverflow(carry)
        prod[idx] = sum
        carry = ovf ? 1 : 0
        idx += 1
      }
    }

    let resultNeg = isNegative != other.isNegative
    let top = prod[prod.count - 1]
    if (top & (UInt64(1) << 63)) != 0 {
      let out = Self.extractTopLimbs(from: prod, count: words)
      return BigFloat(isNegative: resultNeg, exponent: exponent + other.exponent + 1, limbs: out)
    }
    Self.shiftLeftByOne(&prod)
    let out = Self.extractTopLimbs(from: prod, count: words)
    return BigFloat(isNegative: resultNeg, exponent: exponent + other.exponent, limbs: out)
  }

  public func squared(precisionBits: Int? = nil) -> BigFloat {
    multiplied(by: self, precisionBits: precisionBits)
  }

  /// Computes `1 / self` to `precisionBits` accuracy using quadratic Newton-Raphson iteration.
  public func reciprocal(precisionBits: Int? = nil) -> BigFloat {
    guard !isZero else { return .zero }
    let targetBits = precisionBits ?? self.precisionBits
    let workBits = targetBits + 128

    // Normalize `self` to d in [1, 2) so initial Double guess is exact to ~53 bits regardless of exponent.
    let dNorm = BigFloat(isNegative: false, exponent: 0, limbs: limbs).withPrecision(bits: workBits)
    let two = BigFloat(2, precisionBits: workBits)
    var approx = BigFloat(1.0 / dNorm.doubleValue, precisionBits: 128)

    var currentBits = 52
    while currentBits < targetBits + 64 {
      let nextBits = min(workBits, currentBits * 2 + 64)
      let prod = dNorm.multiplied(by: approx, precisionBits: nextBits)
      let residual = two.subtracting(prod, precisionBits: nextBits)
      approx = approx.multiplied(by: residual, precisionBits: nextBits)
      currentBits *= 2
    }

    let finalSign = isNegative
    let finalExp = approx.exponent - exponent
    return BigFloat(isNegative: finalSign, exponent: finalExp, limbs: approx.limbs).withPrecision(bits: targetBits)
  }

  public func divided(by other: BigFloat, precisionBits: Int? = nil) -> BigFloat {
    guard !isZero, !other.isZero else { return .zero }
    let bits = precisionBits ?? max(self.precisionBits, other.precisionBits)
    let inv = other.reciprocal(precisionBits: bits + 64)
    return multiplied(by: inv, precisionBits: bits)
  }

  // MARK: - Equatable, Hashable, Comparable

  public static func == (lhs: BigFloat, rhs: BigFloat) -> Bool {
    if lhs.isZero && rhs.isZero { return true }
    if lhs.isZero != rhs.isZero || lhs.isNegative != rhs.isNegative || lhs.exponent != rhs.exponent {
      return false
    }
    return compareMagnitude(lhs, rhs) == 0
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(isNegative)
    hasher.combine(exponent)
    // Trim trailing zero limbs so equal values with different precisions hash identically.
    var lowestNonZero = 0
    while lowestNonZero < limbs.count && limbs[lowestNonZero] == 0 {
      lowestNonZero += 1
    }
    for idx in lowestNonZero..<limbs.count {
      hasher.combine(limbs[idx])
    }
  }

  static func compareMagnitude(_ lhs: BigFloat, _ rhs: BigFloat) -> Int {
    if lhs.isZero && rhs.isZero { return 0 }
    if lhs.isZero { return -1 }
    if rhs.isZero { return 1 }
    if lhs.exponent != rhs.exponent {
      return lhs.exponent < rhs.exponent ? -1 : 1
    }
    let maxWords = max(lhs.limbs.count, rhs.limbs.count)
    for offset in 0..<maxWords {
      let aIdx = lhs.limbs.count - 1 - offset
      let bIdx = rhs.limbs.count - 1 - offset
      let aWord = aIdx >= 0 ? lhs.limbs[aIdx] : 0
      let bWord = bIdx >= 0 ? rhs.limbs[bIdx] : 0
      if aWord != bWord {
        return aWord < bWord ? -1 : 1
      }
    }
    return 0
  }
}

extension BigFloat: Comparable {
  public static func < (lhs: BigFloat, rhs: BigFloat) -> Bool {
    if lhs.isZero && rhs.isZero { return false }
    if lhs.isNegative != rhs.isNegative {
      return lhs.isNegative
    }
    let cmp = compareMagnitude(lhs, rhs)
    return lhs.isNegative ? (cmp > 0) : (cmp < 0)
  }
}

// MARK: - Internal Limb Arithmetic Helpers

extension BigFloat {
  private static func addSameSign(
    _ lhs: BigFloat,
    _ rhs: BigFloat,
    isNegative: Bool,
    words: Int
  ) -> BigFloat {
    let (big, small) = lhs.exponent >= rhs.exponent ? (lhs, rhs) : (rhs, lhs)
    let shift = big.exponent - small.exponent
    let workWords = words + 1
    var aBuf = alignedLimbs(big.limbs, toCount: workWords, rightShift: 0)
    let bBuf = alignedLimbs(small.limbs, toCount: workWords, rightShift: shift)

    var carry: UInt64 = 0
    for i in 0..<workWords {
      let (s1, c1) = aBuf[i].addingReportingOverflow(bBuf[i])
      let (s2, c2) = s1.addingReportingOverflow(carry)
      aBuf[i] = s2
      carry = (c1 ? 1 : 0) &+ (c2 ? 1 : 0)
    }

    var resultExp = big.exponent
    if carry != 0 {
      shiftRightByOne(&aBuf, topBit: true)
      resultExp += 1
    }
    let out = extractTopLimbs(from: aBuf, count: words)
    return BigFloat(isNegative: isNegative, exponent: resultExp, limbs: out)
  }

  private static func subtractMagnitudes(
    larger: BigFloat,
    smaller: BigFloat,
    isNegative: Bool,
    words: Int
  ) -> BigFloat {
    let shift = larger.exponent - smaller.exponent
    let workWords = words + 1
    var aBuf = alignedLimbs(larger.limbs, toCount: workWords, rightShift: 0)
    let bBuf = alignedLimbs(smaller.limbs, toCount: workWords, rightShift: shift)

    var borrow: UInt64 = 0
    for i in 0..<workWords {
      let (d1, b1) = aBuf[i].subtractingReportingOverflow(bBuf[i])
      let (d2, b2) = d1.subtractingReportingOverflow(borrow)
      aBuf[i] = d2
      borrow = (b1 ? 1 : 0) &+ (b2 ? 1 : 0)
    }

    guard let highestNonZero = aBuf.lastIndex(where: { $0 != 0 }) else {
      return .zero
    }
    let wordShift = (workWords - 1) - highestNonZero
    let bitShift = aBuf[highestNonZero].leadingZeroBitCount
    let totalShift = wordShift * 64 + bitShift
    if totalShift > 0 {
      shiftLeft(&aBuf, byBits: totalShift)
    }
    let out = extractTopLimbs(from: aBuf, count: words)
    return BigFloat(isNegative: isNegative, exponent: larger.exponent - totalShift, limbs: out)
  }

  private static func alignedLimbs(_ src: [UInt64], toCount count: Int, rightShift: Int) -> [UInt64] {
    var out = [UInt64](repeating: 0, count: count)
    if rightShift >= count * 64 { return out }

    // First copy `src` MSB-aligned into `out`
    let srcCount = src.count
    for offset in 0..<min(count, srcCount) {
      out[count - 1 - offset] = src[srcCount - 1 - offset]
    }
    if rightShift == 0 { return out }

    let wordShift = rightShift / 64
    let bitShift = rightShift % 64
    if wordShift > 0 {
      for i in 0..<(count - wordShift) {
        out[i] = out[i + wordShift]
      }
      for i in (count - wordShift)..<count {
        out[i] = 0
      }
    }
    if bitShift > 0 {
      let invShift = 64 - bitShift
      for i in 0..<count {
        let lowPart = out[i] >> bitShift
        let highPart = (i + 1 < count) ? (out[i + 1] << invShift) : 0
        out[i] = lowPart | highPart
      }
    }
    return out
  }

  private static func topLimbs(of src: [UInt64], maxCount: Int) -> [UInt64] {
    if src.count <= maxCount { return src }
    return Array(src[(src.count - maxCount)...])
  }

  private static func extractTopLimbs(from src: [UInt64], count: Int) -> [UInt64] {
    if src.count == count { return src }
    if src.count > count {
      return Array(src[(src.count - count)...])
    }
    var out = [UInt64](repeating: 0, count: count)
    let offset = count - src.count
    for i in 0..<src.count {
      out[offset + i] = src[i]
    }
    return out
  }

  private static func shiftRightByOne(_ buf: inout [UInt64], topBit: Bool) {
    var carry: UInt64 = topBit ? (UInt64(1) << 63) : 0
    for i in stride(from: buf.count - 1, through: 0, by: -1) {
      let nextCarry = (buf[i] & 1) << 63
      buf[i] = (buf[i] >> 1) | carry
      carry = nextCarry
    }
  }

  private static func shiftLeftByOne(_ buf: inout [UInt64]) {
    var carry: UInt64 = 0
    for i in 0..<buf.count {
      let nextCarry = buf[i] >> 63
      buf[i] = (buf[i] << 1) | carry
      carry = nextCarry
    }
  }

  private static func shiftLeft(_ buf: inout [UInt64], byBits totalBits: Int) {
    let count = buf.count
    let wordShift = totalBits / 64
    let bitShift = totalBits % 64
    if wordShift >= count {
      for i in 0..<count { buf[i] = 0 }
      return
    }
    if wordShift > 0 {
      for i in stride(from: count - 1, through: wordShift, by: -1) {
        buf[i] = buf[i - wordShift]
      }
      for i in 0..<wordShift {
        buf[i] = 0
      }
    }
    if bitShift > 0 {
      let invShift = 64 - bitShift
      for i in stride(from: count - 1, through: 0, by: -1) {
        let highPart = buf[i] << bitShift
        let lowPart = i > 0 ? (buf[i - 1] >> invShift) : 0
        buf[i] = highPart | lowPart
      }
    }
  }
}
