import Foundation

/// High-precision emulated double-float pair (`hi + lo`) supporting smooth zoom up to `1e12x`
/// and cleanly producing IEEE-754 `Float` pairs for Metal GPU shaders.
public struct DoubleFloat: Codable, Hashable, Sendable {
  public var hi: Double
  public var lo: Double

  public static let zero = DoubleFloat(hi: 0.0, lo: 0.0)

  public init(hi: Double, lo: Double = 0.0) {
    let sum = hi + lo
    let err = lo - (sum - hi)
    self.hi = sum
    self.lo = err
  }

  public init(_ value: Double) {
    self.hi = value
    self.lo = 0.0
  }

  public var doubleValue: Double {
    hi + lo
  }

  /// Splits this value into an emulated 32-bit float pair `(hi, lo)` (~48 bits of mantissa)
  /// for Metal GPU shaders.
  public var float32Pair: (hi: Float, lo: Float) {
    let high = Float(hi)
    let residual = (hi - Double(high)) + lo
    let low = Float(residual)
    return (high, low)
  }

  public func adding(_ delta: Double) -> DoubleFloat {
    let sum = hi + delta
    let virtualDiff = sum - hi
    let err = (hi - (sum - virtualDiff)) + (delta - virtualDiff) + lo
    return DoubleFloat(hi: sum, lo: err)
  }

  /// High-precision difference `self - other` preserving tiny deltas at deep zoom.
  public func difference(from other: DoubleFloat) -> Double {
    (hi - other.hi) + (lo - other.lo)
  }

  public func clamped(to range: ClosedRange<Double>) -> DoubleFloat {
    let value = doubleValue
    if value < range.lowerBound {
      return DoubleFloat(range.lowerBound)
    }
    if value > range.upperBound {
      return DoubleFloat(range.upperBound)
    }
    return self
  }
}
