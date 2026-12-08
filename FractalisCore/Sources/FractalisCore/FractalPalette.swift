import Foundation

public enum FractalPaletteID: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
  case nebula
  case classicUltra
  case solarFlare
  case abyssalOcean
  case neonCyber
  case goldenHour
  case emeraldMist
  case monochromeInk

  public var id: String { rawValue }
}

public enum ColoringMode: String, Codable, CaseIterable, Hashable, Sendable {
  case smooth
  case banded

  public var displayName: String {
    switch self {
    case .smooth: "Smooth"
    case .banded: "Banded"
    }
  }
}

public enum InteriorStyle: String, Codable, CaseIterable, Hashable, Sendable {
  case black
  case white
  case tinted

  public var displayName: String {
    switch self {
    case .black: "Black"
    case .white: "White"
    case .tinted: "Tinted"
    }
  }
}

public struct FractalPalette: Identifiable, Hashable, Sendable {
  public let id: FractalPaletteID
  public let name: String
  public let stop0: RGBColor
  public let stop1: RGBColor
  public let stop2: RGBColor
  public let stop3: RGBColor
  public let stop4: RGBColor
  public let tintedInterior: RGBColor

  public static let stopPositions: [Double] = [0.00, 0.24, 0.50, 0.74, 0.90, 1.00]
  public static let baseFrequency: Double = 0.032

  public var stops: [RGBColor] {
    [stop0, stop1, stop2, stop3, stop4]
  }

  public init(
    id: FractalPaletteID,
    name: String,
    stop0: RGBColor,
    stop1: RGBColor,
    stop2: RGBColor,
    stop3: RGBColor,
    stop4: RGBColor,
    tintedInterior: RGBColor
  ) {
    self.id = id
    self.name = name
    self.stop0 = stop0
    self.stop1 = stop1
    self.stop2 = stop2
    self.stop3 = stop3
    self.stop4 = stop4
    self.tintedInterior = tintedInterior
  }

  private static func rgb(_ red: Double, _ green: Double, _ blue: Double) -> RGBColor {
    RGBColor(r: red / 255.0, g: green / 255.0, b: blue / 255.0)
  }

  public static let all: [FractalPalette] = [
    FractalPalette(
      id: .nebula,
      name: "Nebula",
      stop0: rgb(11, 9, 21),
      stop1: rgb(61, 30, 122),
      stop2: rgb(139, 92, 246),
      stop3: rgb(56, 189, 248),
      stop4: rgb(245, 233, 255),
      tintedInterior: rgb(6, 4, 13)
    ),
    FractalPalette(
      id: .classicUltra,
      name: "Classic Ultra",
      stop0: rgb(0, 7, 100),
      stop1: rgb(32, 107, 203),
      stop2: rgb(237, 255, 255),
      stop3: rgb(255, 170, 0),
      stop4: rgb(49, 2, 48),
      tintedInterior: rgb(2, 5, 24)
    ),
    FractalPalette(
      id: .solarFlare,
      name: "Solar Flare",
      stop0: rgb(18, 4, 8),
      stop1: rgb(142, 18, 18),
      stop2: rgb(249, 115, 22),
      stop3: rgb(250, 204, 21),
      stop4: rgb(255, 251, 235),
      tintedInterior: rgb(14, 3, 5)
    ),
    FractalPalette(
      id: .abyssalOcean,
      name: "Abyssal Ocean",
      stop0: rgb(3, 11, 26),
      stop1: rgb(12, 74, 110),
      stop2: rgb(6, 182, 212),
      stop3: rgb(103, 232, 249),
      stop4: rgb(236, 254, 255),
      tintedInterior: rgb(2, 8, 18)
    ),
    FractalPalette(
      id: .neonCyber,
      name: "Neon Cyber",
      stop0: rgb(13, 6, 32),
      stop1: rgb(217, 70, 239),
      stop2: rgb(124, 58, 237),
      stop3: rgb(34, 211, 238),
      stop4: rgb(167, 243, 208),
      tintedInterior: rgb(9, 4, 22)
    ),
    FractalPalette(
      id: .goldenHour,
      name: "Golden Hour",
      stop0: rgb(30, 16, 46),
      stop1: rgb(157, 44, 86),
      stop2: rgb(244, 114, 97),
      stop3: rgb(251, 191, 36),
      stop4: rgb(254, 243, 199),
      tintedInterior: rgb(18, 8, 27)
    ),
    FractalPalette(
      id: .emeraldMist,
      name: "Emerald Mist",
      stop0: rgb(4, 21, 16),
      stop1: rgb(15, 81, 50),
      stop2: rgb(16, 185, 129),
      stop3: rgb(110, 231, 183),
      stop4: rgb(236, 253, 245),
      tintedInterior: rgb(3, 14, 10)
    ),
    FractalPalette(
      id: .monochromeInk,
      name: "Monochrome Ink",
      stop0: rgb(9, 9, 11),
      stop1: rgb(63, 63, 70),
      stop2: rgb(161, 161, 170),
      stop3: rgb(250, 250, 250),
      stop4: rgb(113, 113, 122),
      tintedInterior: rgb(5, 5, 7)
    ),
  ]

  public static func palette(for id: FractalPaletteID) -> FractalPalette {
    all.first { $0.id == id } ?? all[0]
  }

  public func interiorColor(for style: InteriorStyle) -> RGBColor {
    switch style {
    case .black:
      RGBColor(r: 0.0, g: 0.0, b: 0.0)
    case .white:
      RGBColor(r: 1.0, g: 1.0, b: 1.0)
    case .tinted:
      tintedInterior
    }
  }

  /// Samples the cyclic 5-stop cosine gradient at normalized position `t` (wrapped to `[0, 1)`).
  public func sample(normalizedPosition t: Double) -> RGBColor {
    let wrapped = PaletteSettings.wrapOffset(t)
    let cyclicStops = [stop0, stop1, stop2, stop3, stop4, stop0]
    let positions = Self.stopPositions

    for index in 0..<(positions.count - 1) {
      let startPos = positions[index]
      let endPos = positions[index + 1]
      if wrapped >= startPos && wrapped <= endPos {
        let localT = (wrapped - startPos) / max(endPos - startPos, 1e-6)
        let mu = (1.0 - cos(localT * .pi)) * 0.5
        let startColor = cyclicStops[index]
        let endColor = cyclicStops[index + 1]
        return RGBColor(
          r: startColor.r * (1.0 - mu) + endColor.r * mu,
          g: startColor.g * (1.0 - mu) + endColor.g * mu,
          b: startColor.b * (1.0 - mu) + endColor.b * mu
        )
      }
    }
    return stop0
  }

  /// Samples either the interior colour (`iteration == nil`) or the exterior cyclic gradient.
  public func sample(iteration: Double?, settings: PaletteSettings) -> RGBColor {
    guard let iteration else {
      return interiorColor(for: settings.interiorStyle)
    }
    let effectiveNu = settings.coloringMode == .banded ? floor(max(0.0, iteration)) : max(0.0, iteration)
    let t = effectiveNu * Self.baseFrequency * settings.density + settings.offset
    return sample(normalizedPosition: t)
  }
}

public struct PaletteSettings: Codable, Equatable, Sendable {
  public static let densityRange: ClosedRange<Double> = 0.25...8.0
  public static let densityLogRange: ClosedRange<Double> = -2.0...3.0
  public static let cycleSpeedRange: ClosedRange<Double> = 0.2...4.0
  public static let baseCycleRate: Double = 0.15

  public var paletteID: FractalPaletteID
  public var offset: Double
  public var density: Double
  public var coloringMode: ColoringMode
  public var interiorStyle: InteriorStyle
  public var cycleSpeed: Double

  public static let `default` = PaletteSettings()

  public var isDefault: Bool {
    self == .default
  }

  public var activePalette: FractalPalette {
    FractalPalette.palette(for: paletteID)
  }

  public var resolvedInteriorColor: RGBColor {
    activePalette.interiorColor(for: interiorStyle)
  }

  public init(
    paletteID: FractalPaletteID = .nebula,
    offset: Double = 0.0,
    density: Double = 1.0,
    coloringMode: ColoringMode = .smooth,
    interiorStyle: InteriorStyle = .black,
    cycleSpeed: Double = 1.0
  ) {
    self.paletteID = paletteID
    self.offset = Self.wrapOffset(offset)
    self.density = Self.clampDensity(density)
    self.coloringMode = coloringMode
    self.interiorStyle = interiorStyle
    self.cycleSpeed = Self.clampCycleSpeed(cycleSpeed)
  }

  public static func wrapOffset(_ value: Double) -> Double {
    guard value.isFinite else { return 0.0 }
    let remainder = value.truncatingRemainder(dividingBy: 1.0)
    let wrapped = remainder < 0.0 ? remainder + 1.0 : remainder
    return wrapped >= 1.0 ? 0.0 : wrapped
  }

  public static func clampDensity(_ value: Double) -> Double {
    guard value.isFinite else { return 1.0 }
    return min(max(value, densityRange.lowerBound), densityRange.upperBound)
  }

  public static func clampCycleSpeed(_ value: Double) -> Double {
    guard value.isFinite else { return 1.0 }
    return min(max(value, cycleSpeedRange.lowerBound), cycleSpeedRange.upperBound)
  }

  public static func formatOffset(_ value: Double) -> String {
    let percent = Int((wrapOffset(value) * 100.0).rounded()) % 100
    return "\(percent)%"
  }

  public static func formatDensity(_ value: Double) -> String {
    let clamped = clampDensity(value)
    if clamped < 1.0 {
      return String(format: "%.2f×", locale: Locale(identifier: "en_US_POSIX"), clamped)
    }
    return String(format: "%.1f×", locale: Locale(identifier: "en_US_POSIX"), clamped)
  }

  public static func formatCycleSpeed(_ value: Double) -> String {
    let clamped = clampCycleSpeed(value)
    return String(format: "%.1f×", locale: Locale(identifier: "en_US_POSIX"), clamped)
  }

  private enum CodingKeys: String, CodingKey {
    case paletteID
    case offset
    case density
    case coloringMode
    case interiorStyle
    case cycleSpeed
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let rawPaletteID = try container.decodeIfPresent(String.self, forKey: .paletteID)
    let paletteID = rawPaletteID.flatMap(FractalPaletteID.init(rawValue:)) ?? .nebula
    let offset = try container.decodeIfPresent(Double.self, forKey: .offset) ?? 0.0
    let density = try container.decodeIfPresent(Double.self, forKey: .density) ?? 1.0
    let rawMode = try container.decodeIfPresent(String.self, forKey: .coloringMode)
    let coloringMode = rawMode.flatMap(ColoringMode.init(rawValue:)) ?? .smooth
    let rawInterior = try container.decodeIfPresent(String.self, forKey: .interiorStyle)
    let interiorStyle = rawInterior.flatMap(InteriorStyle.init(rawValue:)) ?? .black
    let cycleSpeed = try container.decodeIfPresent(Double.self, forKey: .cycleSpeed) ?? 1.0

    self.init(
      paletteID: paletteID,
      offset: offset,
      density: density,
      coloringMode: coloringMode,
      interiorStyle: interiorStyle,
      cycleSpeed: cycleSpeed
    )
  }
}
