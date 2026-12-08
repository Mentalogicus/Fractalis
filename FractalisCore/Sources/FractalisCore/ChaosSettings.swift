import Foundation

public struct ChaosSettings: Codable, Equatable, Sendable {
  public static let minTransforms = 2
  public static let maxTransforms = 8
  public static let pointBudgetRange: ClosedRange<Int> = 50_000...2_000_000
  public static let pointBudgetStep = 50_000
  public static let maxZoom: Double = 10_000.0

  public var presetID: ChaosPresetID
  public var transforms: [AffineTransform2D]
  public var selectedTransformIndex: Int
  public var pointBudget: Int
  public var coloringMode: ChaosColoringMode

  public static let `default` = ChaosSettings()

  public init(
    presetID: ChaosPresetID = .barnsleyFern,
    transforms: [AffineTransform2D]? = nil,
    selectedTransformIndex: Int = 1,
    pointBudget: Int = 500_000,
    coloringMode: ChaosColoringMode = .density
  ) {
    let preset = ChaosPreset.preset(for: presetID)
    let rawTransforms = transforms ?? preset.transforms
    let validTransforms =
      rawTransforms.count >= Self.minTransforms
      ? Array(rawTransforms.prefix(Self.maxTransforms))
      : preset.transforms
    self.presetID = presetID
    self.transforms = validTransforms
    self.selectedTransformIndex = min(max(0, selectedTransformIndex), validTransforms.count - 1)
    self.pointBudget = Self.clampPointBudget(pointBudget)
    self.coloringMode = coloringMode
  }

  public var activePreset: ChaosPreset {
    ChaosPreset.preset(for: presetID)
  }

  public var selectedTransform: AffineTransform2D {
    let safeIndex = min(max(0, selectedTransformIndex), max(0, transforms.count - 1))
    return transforms[safeIndex]
  }

  public var canAddTransform: Bool {
    transforms.count < Self.maxTransforms
  }

  public var canRemoveTransform: Bool {
    transforms.count > Self.minTransforms
  }

  public var normalizedProbabilities: [Double] {
    let total = transforms.reduce(0.0) { $0 + max(0.001, $1.weight) }
    guard total > 0 else {
      return Array(repeating: 1.0 / Double(max(1, transforms.count)), count: transforms.count)
    }
    return transforms.map { max(0.001, $0.weight) / total }
  }

  public static func clampPointBudget(_ value: Int) -> Int {
    let clamped = min(pointBudgetRange.upperBound, max(pointBudgetRange.lowerBound, value))
    let snapped = ((clamped + pointBudgetStep / 2) / pointBudgetStep) * pointBudgetStep
    return min(pointBudgetRange.upperBound, max(pointBudgetRange.lowerBound, snapped))
  }

  public static func formatPointCount(_ count: Int) -> String {
    let safe = max(0, count)
    if safe >= 1_000_000 {
      let millions = Double(safe) / 1_000_000.0
      return String(format: "%.1fM", locale: Locale(identifier: "en_US_POSIX"), millions)
    }
    let thousands = Int((Double(safe) / 1_000.0).rounded())
    return "\(thousands)k"
  }
}
