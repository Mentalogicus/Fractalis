import Foundation

/// Single-precision floating-point value with an extended 32-bit binary exponent (`mantissa * 2^exponent`),
/// preventing IEEE-754 `Float` (`1e-38`) and `Double` (`1e-308`) underflow at extreme zoom depths.
public struct FloatExp: Equatable, Hashable, Sendable {
  public var mantissa: Float
  public var exponent: Int32

  public static let zero = FloatExp(mantissa: 0.0, exponent: 0)

  public init(mantissa: Float, exponent: Int32) {
    if mantissa == 0.0 || !mantissa.isFinite {
      self.mantissa = 0.0
      self.exponent = 0
      return
    }
    let absM = abs(mantissa)
    let expDelta = Int32(floor(log2(Double(absM))))
    let scaled = Float(Double(mantissa) * Foundation.pow(2.0, Double(-expDelta)))
    self.mantissa = scaled
    self.exponent = exponent &+ expDelta
  }

  public init(_ value: Double) {
    if value == 0.0 || !value.isFinite {
      self.mantissa = 0.0
      self.exponent = 0
      return
    }
    let exp = Int32(floor(log2(abs(value))))
    let scaled = Float(value * Foundation.pow(2.0, Double(-exp)))
    self.mantissa = scaled
    self.exponent = exp
  }

  /// Creates `10^log10Value` directly as a normalized `FloatExp` without overflowing or underflowing `Double`.
  public static func powerOfTen(_ log10Value: Double) -> FloatExp {
    guard log10Value.isFinite else { return .zero }
    let log2Value = log10Value * 3.32192809488736234787031942948939017586
    let intExp = floor(log2Value)
    let frac = log2Value - intExp
    let mantissa = Float(Foundation.pow(2.0, frac))
    let clampedExp = Int32(clamping: Int64(intExp))
    return FloatExp(mantissa: mantissa, exponent: clampedExp)
  }

  public var doubleValue: Double {
    guard mantissa != 0.0 else { return 0.0 }
    return Double(mantissa) * Foundation.pow(2.0, Double(exponent))
  }

  public func multiplied(by scalar: Double) -> FloatExp {
    guard mantissa != 0.0, scalar != 0.0, scalar.isFinite else { return .zero }
    let scalarExp = Int32(floor(log2(abs(scalar))))
    let scalarMantissa = scalar * Foundation.pow(2.0, Double(-scalarExp))
    return FloatExp(mantissa: Float(Double(mantissa) * scalarMantissa), exponent: exponent &+ scalarExp)
  }

  public func divided(by scalar: Double) -> FloatExp {
    guard scalar != 0.0, scalar.isFinite else { return .zero }
    return multiplied(by: 1.0 / scalar)
  }

  public static func * (lhs: FloatExp, rhs: FloatExp) -> FloatExp {
    guard lhs.mantissa != 0.0, rhs.mantissa != 0.0 else { return .zero }
    return FloatExp(mantissa: lhs.mantissa * rhs.mantissa, exponent: lhs.exponent &+ rhs.exponent)
  }

  public static func / (lhs: FloatExp, rhs: FloatExp) -> FloatExp {
    guard lhs.mantissa != 0.0, rhs.mantissa != 0.0 else { return .zero }
    return FloatExp(mantissa: lhs.mantissa / rhs.mantissa, exponent: lhs.exponent &- rhs.exponent)
  }
}
