import Foundation

public enum FractalKind: String, Codable, CaseIterable, Hashable, Sendable {
  case mandelbrot
  case julia

  public var displayName: String {
    switch self {
    case .mandelbrot: "Mandelbrot"
    case .julia: "Julia"
    }
  }
}

public enum IterationMode: String, Codable, Hashable, Sendable {
  case auto
  case manual
}

public struct ViewportState: Codable, Hashable, Sendable {
  public var centerReal: DoubleFloat
  public var centerImag: DoubleFloat
  public var zoom: Double

  public static let defaultMandelbrot = ViewportState(
    centerReal: DoubleFloat(-0.5),
    centerImag: .zero,
    zoom: 1.0
  )

  public static let defaultJulia = ViewportState(
    centerReal: .zero,
    centerImag: .zero,
    zoom: 1.0
  )

  public static func defaultViewport(for kind: FractalKind) -> ViewportState {
    switch kind {
    case .mandelbrot: .defaultMandelbrot
    case .julia: .defaultJulia
    }
  }

  public init(centerReal: DoubleFloat, centerImag: DoubleFloat, zoom: Double) {
    self.centerReal = centerReal.clamped(to: FractalMath.coordinateRange)
    self.centerImag = centerImag.clamped(to: FractalMath.coordinateRange)
    self.zoom = FractalMath.clampZoom(zoom)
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
  public var mandelbrotHistory: [ViewportState]
  public var juliaHistory: [ViewportState]
  public var iterationMode: IterationMode
  public var manualIterations: Int
  public var juliaReal: Double
  public var juliaImag: Double
  public var isControlsOpen: Bool
  public var palette: PaletteSettings

  /// Session-only state: excluded from persistence so cold launch always starts false.
  public var isPureCanvas: Bool
  public var isCyclingPalette: Bool
  public var isPaletteBarOpen: Bool

  public static let `default` = ExplorerState()

  public init(
    activeFractal: FractalKind = .mandelbrot,
    mandelbrotView: ViewportState = .defaultMandelbrot,
    juliaView: ViewportState = .defaultJulia,
    mandelbrotHistory: [ViewportState] = [],
    juliaHistory: [ViewportState] = [],
    iterationMode: IterationMode = .auto,
    manualIterations: Int = 256,
    juliaReal: Double = JuliaPreset.defaultPreset.real,
    juliaImag: Double = JuliaPreset.defaultPreset.imag,
    isControlsOpen: Bool = false,
    palette: PaletteSettings = .default,
    isPureCanvas: Bool = false,
    isCyclingPalette: Bool = false,
    isPaletteBarOpen: Bool = false
  ) {
    self.activeFractal = activeFractal
    self.mandelbrotView = mandelbrotView
    self.juliaView = juliaView
    self.mandelbrotHistory = Array(mandelbrotHistory.suffix(FractalMath.maxHistoryEntries))
    self.juliaHistory = Array(juliaHistory.suffix(FractalMath.maxHistoryEntries))
    self.iterationMode = iterationMode
    self.manualIterations = FractalMath.clampManualIterations(manualIterations)
    self.juliaReal = FractalMath.clampJuliaParameter(juliaReal)
    self.juliaImag = FractalMath.clampJuliaParameter(juliaImag)
    self.isControlsOpen = isControlsOpen
    self.palette = palette
    self.isPureCanvas = isPureCanvas
    self.isCyclingPalette = isCyclingPalette
    self.isPaletteBarOpen = isPaletteBarOpen
  }

  public var activeViewport: ViewportState {
    get {
      switch activeFractal {
      case .mandelbrot: mandelbrotView
      case .julia: juliaView
      }
    }
    set {
      switch activeFractal {
      case .mandelbrot: mandelbrotView = newValue
      case .julia: juliaView = newValue
      }
    }
  }

  public var activeHistory: [ViewportState] {
    get {
      switch activeFractal {
      case .mandelbrot: mandelbrotHistory
      case .julia: juliaHistory
      }
    }
    set {
      let trimmed = Array(newValue.suffix(FractalMath.maxHistoryEntries))
      switch activeFractal {
      case .mandelbrot: mandelbrotHistory = trimmed
      case .julia: juliaHistory = trimmed
      }
    }
  }

  public var canStepBack: Bool {
    !activeHistory.isEmpty
  }

  public var activeIterations: Int {
    switch iterationMode {
    case .auto:
      FractalMath.computeAutoIterations(zoom: activeViewport.zoom)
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
    case mandelbrotHistory
    case juliaHistory
    case iterationMode
    case manualIterations
    case juliaReal
    case juliaImag
    case isControlsOpen
    case palette
  }

  public init(from decoder: Decoder) throws {
    let container = try decoder.container(keyedBy: CodingKeys.self)
    let activeFractal = try container.decode(FractalKind.self, forKey: .activeFractal)
    let mandelbrotView = try container.decode(ViewportState.self, forKey: .mandelbrotView)
    let juliaView = try container.decode(ViewportState.self, forKey: .juliaView)
    let mandelbrotHistory = try container.decode([ViewportState].self, forKey: .mandelbrotHistory)
    let juliaHistory = try container.decode([ViewportState].self, forKey: .juliaHistory)
    let iterationMode = try container.decode(IterationMode.self, forKey: .iterationMode)
    let manualIterations = try container.decode(Int.self, forKey: .manualIterations)
    let juliaReal = try container.decode(Double.self, forKey: .juliaReal)
    let juliaImag = try container.decode(Double.self, forKey: .juliaImag)
    let isControlsOpen = try container.decode(Bool.self, forKey: .isControlsOpen)
    let palette = try container.decodeIfPresent(PaletteSettings.self, forKey: .palette) ?? .default

    self.init(
      activeFractal: activeFractal,
      mandelbrotView: mandelbrotView,
      juliaView: juliaView,
      mandelbrotHistory: mandelbrotHistory,
      juliaHistory: juliaHistory,
      iterationMode: iterationMode,
      manualIterations: manualIterations,
      juliaReal: juliaReal,
      juliaImag: juliaImag,
      isControlsOpen: isControlsOpen,
      palette: palette,
      isPureCanvas: false,
      isCyclingPalette: false,
      isPaletteBarOpen: false
    )
  }
}
