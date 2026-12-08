import Foundation

public enum FractalKind: String, Codable, CaseIterable, Hashable, Sendable {
  case mandelbrot
  case julia
  case chaos

  public var displayName: String {
    switch self {
    case .mandelbrot: "Mandelbrot"
    case .julia: "Julia"
    case .chaos: "Chaos"
    }
  }
}

public enum IterationMode: String, Codable, Hashable, Sendable {
  case auto
  case manual
}

public struct ViewportState: Codable, Hashable, Sendable {
  public var centerRealBig: BigFloat
  public var centerImagBig: BigFloat
  public var log10Zoom: Double

  public static let defaultMandelbrot = ViewportState(
    centerRealBig: BigFloat(-0.5, precisionBits: BigFloat.defaultPrecisionBits),
    centerImagBig: .zero,
    log10Zoom: 0.0
  )

  public static let defaultJulia = ViewportState(
    centerRealBig: .zero,
    centerImagBig: .zero,
    log10Zoom: 0.0
  )

  public static let defaultChaos = ViewportState(
    centerRealBig: .zero,
    centerImagBig: .zero,
    log10Zoom: 0.0
  )

  public static func defaultViewport(for kind: FractalKind) -> ViewportState {
    switch kind {
    case .mandelbrot: .defaultMandelbrot
    case .julia: .defaultJulia
    case .chaos: .defaultChaos
    }
  }

  public init(centerRealBig: BigFloat, centerImagBig: BigFloat, log10Zoom: Double) {
    let clampedLog10 = FractalMath.clampLog10Zoom(log10Zoom)
    let requiredBits = BigFloat.requiredPrecisionBits(forLog10Zoom: clampedLog10)
    let targetBits = max(requiredBits, max(centerRealBig.precisionBits, centerImagBig.precisionBits))
    self.log10Zoom = clampedLog10
    self.centerRealBig = centerRealBig.clamped(to: FractalMath.coordinateRange, precisionBits: targetBits)
      .withPrecision(bits: targetBits)
    self.centerImagBig = centerImagBig.clamped(to: FractalMath.coordinateRange, precisionBits: targetBits)
      .withPrecision(bits: targetBits)
  }

  public init(centerReal: DoubleFloat, centerImag: DoubleFloat, zoom: Double) {
    let clampedZoom = FractalMath.clampZoom(zoom)
    let log10Value = log10(clampedZoom)
    let requiredBits = BigFloat.requiredPrecisionBits(forLog10Zoom: log10Value)
    self.init(
      centerRealBig: BigFloat(centerReal, precisionBits: requiredBits),
      centerImagBig: BigFloat(centerImag, precisionBits: requiredBits),
      log10Zoom: log10Value
    )
  }

  public var centerReal: DoubleFloat {
    centerRealBig.doubleFloatValue
  }

  public var centerImag: DoubleFloat {
    centerImagBig.doubleFloatValue
  }

  public var zoom: Double {
    if abs(log10Zoom - FractalMath.minLog10Zoom) < 1e-12 {
      return FractalMath.minZoom
    }
    if log10Zoom >= 308.0 {
      return .greatestFiniteMagnitude
    }
    return pow(10.0, log10Zoom)
  }

  public var isDeepZoom: Bool {
    log10Zoom >= FractalMath.deepZoomThresholdLog10
  }

  public var usesScaledPerturbation: Bool {
    log10Zoom >= FractalMath.scaledPerturbationThresholdLog10
  }

  private enum CodingKeys: String, CodingKey {
    case centerRealDecimal
    case centerImagDecimal
    case log10Zoom
    case centerReal
    case centerImag
    case zoom
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let decodedLog10: Double
    if let log10Value = try container.decodeIfPresent(Double.self, forKey: .log10Zoom) {
      decodedLog10 = FractalMath.clampLog10Zoom(log10Value)
    } else if let legacyZoom = try container.decodeIfPresent(Double.self, forKey: .zoom) {
      decodedLog10 = FractalMath.clampLog10Zoom(log10(FractalMath.clampZoom(legacyZoom)))
    } else {
      decodedLog10 = 0.0
    }

    let requiredBits = BigFloat.requiredPrecisionBits(forLog10Zoom: decodedLog10)
    let reBig: BigFloat
    let imBig: BigFloat

    let reStr = try container.decodeIfPresent(String.self, forKey: .centerRealDecimal)
    let imStr = try container.decodeIfPresent(String.self, forKey: .centerImagDecimal)
    let parsedRe = reStr.flatMap { BigFloat(decimalString: $0, precisionBits: requiredBits) }
    let parsedIm = imStr.flatMap { BigFloat(decimalString: $0, precisionBits: requiredBits) }

    if let parsedRe, let parsedIm {
      reBig = parsedRe
      imBig = parsedIm
    } else {
      let legacyRe = try container.decode(DoubleFloat.self, forKey: .centerReal)
      let legacyIm = try container.decode(DoubleFloat.self, forKey: .centerImag)
      reBig = BigFloat(legacyRe, precisionBits: requiredBits)
      imBig = BigFloat(legacyIm, precisionBits: requiredBits)
    }

    self.init(centerRealBig: reBig, centerImagBig: imBig, log10Zoom: decodedLog10)
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    let bits = max(centerRealBig.precisionBits, centerImagBig.precisionBits)
    let binaryDigits = Int(ceil(Double(bits) * 0.30103)) + 3
    let digits = max(FractalMath.requiredCoordinateDecimals(forLog10Zoom: log10Zoom) + 6, binaryDigits)
    try container.encode(centerRealBig.toDecimalString(fractionalDigits: digits), forKey: .centerRealDecimal)
    try container.encode(centerImagBig.toDecimalString(fractionalDigits: digits), forKey: .centerImagDecimal)
    try container.encode(log10Zoom, forKey: .log10Zoom)
    if log10Zoom < 300.0 {
      try container.encode(zoom, forKey: .zoom)
    }
  }
}

public struct JuliaPreset: Identifiable, Hashable, Sendable {
  public let id: String
  public let name: String
  public let real: Double
  public let imag: Double

  public static let curated: [JuliaPreset] = [
    JuliaPreset(id: "seahorse-spiral", name: "Seahorse Spiral", real: -0.745, imag: 0.186),
    JuliaPreset(id: "douadys-rabbit", name: "Douady's Rabbit", real: -0.123, imag: 0.745),
    JuliaPreset(id: "dendrite", name: "Dendrite", real: 0.000, imag: 1.000),
    JuliaPreset(id: "san-marco", name: "San Marco", real: -0.750, imag: 0.000),
    JuliaPreset(id: "siegel-disk", name: "Siegel Disk", real: -0.391, imag: -0.587),
  ]

  public static let defaultPreset = curated[0]

  public init(id: String, name: String, real: Double, imag: Double) {
    self.id = id
    self.name = name
    self.real = real
    self.imag = imag
  }
}

public struct ExplorerState: Codable, Equatable, Sendable {
  public var activeFractal: FractalKind
  public var mandelbrotView: ViewportState
  public var juliaView: ViewportState
  public var chaosView: ViewportState
  public var mandelbrotHistory: [ViewportState]
  public var juliaHistory: [ViewportState]
  public var chaosHistory: [ViewportState]
  public var iterationMode: IterationMode
  public var manualIterations: Int
  public var juliaRealBig: BigFloat
  public var juliaImagBig: BigFloat
  public var isControlsOpen: Bool
  public var palette: PaletteSettings
  public var chaos: ChaosSettings
  public var isCrashReportingEnabled: Bool

  /// Session-only state: excluded from persistence so cold launch always starts false.
  public var isPureCanvas: Bool
  public var isCyclingPalette: Bool
  public var isPaletteBarOpen: Bool
  public var isMandelbrotToJuliaActive: Bool
  public var linkedJuliaRealBig: BigFloat
  public var linkedJuliaImagBig: BigFloat
  public var isChaosPlaying: Bool
  public var isEditingChaosFrames: Bool
  public var chaosReplayToken: UInt64

  public static let `default` = ExplorerState()

  public var linkedJuliaReal: Double { linkedJuliaRealBig.doubleValue }
  public var linkedJuliaImag: Double { linkedJuliaImagBig.doubleValue }

  public var juliaReal: Double {
    get { juliaRealBig.doubleValue }
    set {
      juliaRealBig = BigFloat(
        FractalMath.clampJuliaParameter(newValue),
        precisionBits: BigFloat.defaultPrecisionBits
      )
    }
  }

  public var juliaImag: Double {
    get { juliaImagBig.doubleValue }
    set {
      juliaImagBig = BigFloat(
        FractalMath.clampJuliaParameter(newValue),
        precisionBits: BigFloat.defaultPrecisionBits
      )
    }
  }

  public init(
    activeFractal: FractalKind = .mandelbrot,
    mandelbrotView: ViewportState = .defaultMandelbrot,
    juliaView: ViewportState = .defaultJulia,
    chaosView: ViewportState = .defaultChaos,
    mandelbrotHistory: [ViewportState] = [],
    juliaHistory: [ViewportState] = [],
    chaosHistory: [ViewportState] = [],
    iterationMode: IterationMode = .auto,
    manualIterations: Int = 256,
    juliaReal: Double = JuliaPreset.defaultPreset.real,
    juliaImag: Double = JuliaPreset.defaultPreset.imag,
    juliaRealBig: BigFloat? = nil,
    juliaImagBig: BigFloat? = nil,
    isControlsOpen: Bool = false,
    palette: PaletteSettings = .default,
    chaos: ChaosSettings = .default,
    isCrashReportingEnabled: Bool = true,
    isPureCanvas: Bool = false,
    isCyclingPalette: Bool = false,
    isPaletteBarOpen: Bool = false,
    isMandelbrotToJuliaActive: Bool = false,
    linkedJuliaRealBig: BigFloat? = nil,
    linkedJuliaImagBig: BigFloat? = nil,
    isChaosPlaying: Bool = true,
    isEditingChaosFrames: Bool = false,
    chaosReplayToken: UInt64 = 0
  ) {
    self.activeFractal = activeFractal
    self.mandelbrotView = mandelbrotView
    self.juliaView = juliaView
    self.chaosView = chaosView
    self.mandelbrotHistory = Array(mandelbrotHistory.suffix(FractalMath.maxHistoryEntries))
    self.juliaHistory = Array(juliaHistory.suffix(FractalMath.maxHistoryEntries))
    self.chaosHistory = Array(chaosHistory.suffix(FractalMath.maxHistoryEntries))
    self.iterationMode = iterationMode
    self.manualIterations = FractalMath.clampManualIterations(manualIterations)
    if let reBig = juliaRealBig {
      self.juliaRealBig = reBig.clamped(to: FractalMath.juliaParameterRange)
    } else {
      self.juliaRealBig = BigFloat(
        FractalMath.clampJuliaParameter(juliaReal),
        precisionBits: BigFloat.defaultPrecisionBits
      )
    }
    if let imBig = juliaImagBig {
      self.juliaImagBig = imBig.clamped(to: FractalMath.juliaParameterRange)
    } else {
      self.juliaImagBig = BigFloat(
        FractalMath.clampJuliaParameter(juliaImag),
        precisionBits: BigFloat.defaultPrecisionBits
      )
    }
    self.isControlsOpen = isControlsOpen
    self.palette = palette
    self.chaos = chaos
    self.isCrashReportingEnabled = isCrashReportingEnabled
    self.isPureCanvas = isPureCanvas
    self.isCyclingPalette = isCyclingPalette
    self.isPaletteBarOpen = isPaletteBarOpen
    self.isMandelbrotToJuliaActive = isMandelbrotToJuliaActive && activeFractal == .mandelbrot
    self.linkedJuliaRealBig = linkedJuliaRealBig ?? self.juliaRealBig
    self.linkedJuliaImagBig = linkedJuliaImagBig ?? self.juliaImagBig
    self.isChaosPlaying = isChaosPlaying
    self.isEditingChaosFrames = isEditingChaosFrames
    self.chaosReplayToken = chaosReplayToken
  }

  public var activeViewport: ViewportState {
    get {
      switch activeFractal {
      case .mandelbrot: mandelbrotView
      case .julia: juliaView
      case .chaos: chaosView
      }
    }
    set {
      switch activeFractal {
      case .mandelbrot: mandelbrotView = newValue
      case .julia: juliaView = newValue
      case .chaos: chaosView = newValue
      }
    }
  }

  public var activeHistory: [ViewportState] {
    get {
      switch activeFractal {
      case .mandelbrot: mandelbrotHistory
      case .julia: juliaHistory
      case .chaos: chaosHistory
      }
    }
    set {
      let trimmed = Array(newValue.suffix(FractalMath.maxHistoryEntries))
      switch activeFractal {
      case .mandelbrot: mandelbrotHistory = trimmed
      case .julia: juliaHistory = trimmed
      case .chaos: chaosHistory = trimmed
      }
    }
  }

  public var canStepBack: Bool {
    !activeHistory.isEmpty
  }

  public var activeIterations: Int {
    switch iterationMode {
    case .auto:
      FractalMath.computeAutoIterations(log10Zoom: activeViewport.log10Zoom)
    case .manual:
      manualIterations
    }
  }

  public var matchingJuliaPreset: JuliaPreset? {
    JuliaPreset.curated.first { preset in
      abs(preset.real - juliaReal) < 0.0005 && abs(preset.imag - juliaImag) < 0.0005
    }
  }

  private enum CodingKeys: String, CodingKey {
    case activeFractal
    case mandelbrotView
    case juliaView
    case chaosView
    case mandelbrotHistory
    case juliaHistory
    case chaosHistory
    case iterationMode
    case manualIterations
    case juliaReal
    case juliaImag
    case juliaRealDecimal
    case juliaImagDecimal
    case isControlsOpen
    case palette
    case chaos
    case isCrashReportingEnabled
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let activeFractal = try container.decode(FractalKind.self, forKey: .activeFractal)
    let mandelbrotView = try container.decode(ViewportState.self, forKey: .mandelbrotView)
    let juliaView = try container.decode(ViewportState.self, forKey: .juliaView)
    let chaosView = try container.decodeIfPresent(ViewportState.self, forKey: .chaosView) ?? .defaultChaos
    let mandelbrotHistory = try container.decode([ViewportState].self, forKey: .mandelbrotHistory)
    let juliaHistory = try container.decode([ViewportState].self, forKey: .juliaHistory)
    let chaosHistory = try container.decodeIfPresent([ViewportState].self, forKey: .chaosHistory) ?? []
    let iterationMode = try container.decode(IterationMode.self, forKey: .iterationMode)
    let manualIterations = try container.decode(Int.self, forKey: .manualIterations)
    let isControlsOpen = try container.decode(Bool.self, forKey: .isControlsOpen)
    let palette = try container.decodeIfPresent(PaletteSettings.self, forKey: .palette) ?? .default
    let chaos = try container.decodeIfPresent(ChaosSettings.self, forKey: .chaos) ?? .default
    let isCrashReportingEnabled =
      try container.decodeIfPresent(Bool.self, forKey: .isCrashReportingEnabled) ?? true

    let juliaReStr = try container.decodeIfPresent(String.self, forKey: .juliaRealDecimal)
    let juliaImStr = try container.decodeIfPresent(String.self, forKey: .juliaImagDecimal)
    let maxDigits = max(juliaReStr?.count ?? 0, juliaImStr?.count ?? 0)
    let juliaBits = max(BigFloat.defaultPrecisionBits, ((Int(ceil(Double(maxDigits) * 3.33)) + 127) / 64) * 64)

    let parsedReBig = juliaReStr.flatMap { BigFloat(decimalString: $0, precisionBits: juliaBits) }
    let parsedImBig = juliaImStr.flatMap { BigFloat(decimalString: $0, precisionBits: juliaBits) }
    let legacyRe = try container.decodeIfPresent(Double.self, forKey: .juliaReal) ?? JuliaPreset.defaultPreset.real
    let legacyIm = try container.decodeIfPresent(Double.self, forKey: .juliaImag) ?? JuliaPreset.defaultPreset.imag

    self.init(
      activeFractal: activeFractal,
      mandelbrotView: mandelbrotView,
      juliaView: juliaView,
      chaosView: chaosView,
      mandelbrotHistory: mandelbrotHistory,
      juliaHistory: juliaHistory,
      chaosHistory: chaosHistory,
      iterationMode: iterationMode,
      manualIterations: manualIterations,
      juliaReal: legacyRe,
      juliaImag: legacyIm,
      juliaRealBig: parsedReBig,
      juliaImagBig: parsedImBig,
      isControlsOpen: isControlsOpen,
      palette: palette,
      chaos: chaos,
      isCrashReportingEnabled: isCrashReportingEnabled,
      isPureCanvas: false,
      isCyclingPalette: false,
      isPaletteBarOpen: false
    )
  }

  public func encode(to encoder: Encoder) throws {
    var container = encoder.container(keyedBy: CodingKeys.self)
    try container.encode(activeFractal, forKey: .activeFractal)
    try container.encode(mandelbrotView, forKey: .mandelbrotView)
    try container.encode(juliaView, forKey: .juliaView)
    try container.encode(chaosView, forKey: .chaosView)
    try container.encode(mandelbrotHistory, forKey: .mandelbrotHistory)
    try container.encode(juliaHistory, forKey: .juliaHistory)
    try container.encode(chaosHistory, forKey: .chaosHistory)
    try container.encode(iterationMode, forKey: .iterationMode)
    try container.encode(manualIterations, forKey: .manualIterations)
    try container.encode(juliaReal, forKey: .juliaReal)
    try container.encode(juliaImag, forKey: .juliaImag)
    let bits = max(juliaRealBig.precisionBits, juliaImagBig.precisionBits)
    let digits = Int(ceil(Double(bits) * 0.30103)) + 3
    try container.encode(juliaRealBig.toDecimalString(fractionalDigits: digits), forKey: .juliaRealDecimal)
    try container.encode(juliaImagBig.toDecimalString(fractionalDigits: digits), forKey: .juliaImagDecimal)
    try container.encode(isControlsOpen, forKey: .isControlsOpen)
    try container.encode(palette, forKey: .palette)
    try container.encode(chaos, forKey: .chaos)
    try container.encode(isCrashReportingEnabled, forKey: .isCrashReportingEnabled)
  }
}
