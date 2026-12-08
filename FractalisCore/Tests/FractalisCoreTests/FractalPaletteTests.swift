import Foundation
import Testing

@testable import FractalisCore

@Suite("Colour palettes and cycling")
struct FractalPaletteTests {
  @Test("All 8 curated cyclic palettes exist, wrap seamlessly, and expose display names")
  func paletteCatalogAndCyclicWrap() {
    #expect(FractalPalette.all.count == 8)
    #expect(Set(FractalPalette.all.map(\.id)).count == 8)
    #expect(Set(FractalPalette.all.map(\.name)).count == 8)

    for id in FractalPaletteID.allCases {
      let palette = FractalPalette.palette(for: id)
      #expect(palette.id == id)
      #expect(palette.stops.count == 5)

      let atZero = palette.sample(normalizedPosition: 0.0)
      let atOne = palette.sample(normalizedPosition: 1.0)
      let atTwo = palette.sample(normalizedPosition: 2.0)
      let nearWrap = palette.sample(normalizedPosition: 0.9999)

      #expect(abs(atZero.r - atOne.r) < 1e-6)
      #expect(abs(atZero.g - atOne.g) < 1e-6)
      #expect(abs(atZero.b - atOne.b) < 1e-6)
      #expect(abs(atZero.r - atTwo.r) < 1e-6)
      #expect(abs(nearWrap.r - atZero.r) < 0.02)
      #expect(abs(nearWrap.g - atZero.g) < 0.02)
      #expect(abs(nearWrap.b - atZero.b) < 0.02)

      // Mid-stop sampling exercises every segment of the 5-stop cosine spline
      for pos in [0.12, 0.37, 0.62, 0.82, 0.95] {
        let color = palette.sample(normalizedPosition: pos)
        #expect(color.r >= 0.0 && color.r <= 1.0)
        #expect(color.g >= 0.0 && color.g <= 1.0)
        #expect(color.b >= 0.0 && color.b <= 1.0)
      }
    }

    #expect(ColoringMode.smooth.displayName == "Smooth")
    #expect(ColoringMode.banded.displayName == "Banded")
    #expect(InteriorStyle.black.displayName == "Black")
    #expect(InteriorStyle.white.displayName == "White")
    #expect(InteriorStyle.tinted.displayName == "Tinted")
  }

  @Test("Smooth vs banded colouring and interior styles match specification")
  func smoothBandedAndInteriorStyles() {
    let nebula = FractalPalette.palette(for: .nebula)

    let blackSettings = PaletteSettings(paletteID: .nebula, interiorStyle: .black)
    let whiteSettings = PaletteSettings(paletteID: .nebula, interiorStyle: .white)
    let tintedSettings = PaletteSettings(paletteID: .nebula, interiorStyle: .tinted)

    #expect(nebula.sample(iteration: nil, settings: blackSettings) == RGBColor(r: 0, g: 0, b: 0))
    #expect(nebula.sample(iteration: nil, settings: whiteSettings) == RGBColor(r: 1, g: 1, b: 1))
    #expect(nebula.sample(iteration: nil, settings: tintedSettings) == nebula.tintedInterior)
    #expect(tintedSettings.resolvedInteriorColor == nebula.tintedInterior)

    // Banded ignores fractional iteration part; smooth differentiates fractional steps
    let smoothSettings = PaletteSettings(paletteID: .solarFlare, coloringMode: .smooth)
    let bandedSettings = PaletteSettings(paletteID: .solarFlare, coloringMode: .banded)
    let solar = FractalPalette.palette(for: .solarFlare)

    let bandedA = solar.sample(iteration: 12.1, settings: bandedSettings)
    let bandedB = solar.sample(iteration: 12.9, settings: bandedSettings)
    #expect(bandedA == bandedB)

    let smoothA = solar.sample(iteration: 12.1, settings: smoothSettings)
    let smoothB = solar.sample(iteration: 12.9, settings: smoothSettings)
    #expect(smoothA != smoothB)
  }

  @Test("Clamping, wrapping, and formatters enforce specification bounds")
  func clampingWrappingAndFormatting() {
    #expect(abs(PaletteSettings.wrapOffset(-0.25) - 0.75) < 1e-9)
    #expect(abs(PaletteSettings.wrapOffset(1.35) - 0.35) < 1e-9)
    #expect(PaletteSettings.wrapOffset(.nan) == 0.0)
    #expect(PaletteSettings.wrapOffset(.infinity) == 0.0)

    #expect(PaletteSettings.clampDensity(0.01) == 0.25)
    #expect(PaletteSettings.clampDensity(20.0) == 8.0)
    #expect(PaletteSettings.clampDensity(.nan) == 1.0)

    #expect(PaletteSettings.clampCycleSpeed(0.0) == 0.2)
    #expect(PaletteSettings.clampCycleSpeed(10.0) == 4.0)
    #expect(PaletteSettings.clampCycleSpeed(.infinity) == 1.0)

    #expect(PaletteSettings.formatOffset(0.0) == "0%")
    #expect(PaletteSettings.formatOffset(0.42) == "42%")
    #expect(PaletteSettings.formatOffset(0.999) == "0%")

    #expect(PaletteSettings.formatDensity(0.25) == "0.25×")
    #expect(PaletteSettings.formatDensity(0.5) == "0.50×")
    #expect(PaletteSettings.formatDensity(1.0) == "1.0×")
    #expect(PaletteSettings.formatDensity(8.0) == "8.0×")

    #expect(PaletteSettings.formatCycleSpeed(0.2) == "0.2×")
    #expect(PaletteSettings.formatCycleSpeed(1.5) == "1.5×")
    #expect(PaletteSettings.formatCycleSpeed(4.0) == "4.0×")
  }

  @Test("Engine palette controls, live cycling, Reset View independence, and sheet coordination")
  func enginePaletteBehaviour() {
    var engine = ExplorerEngine()
    #expect(engine.state.palette.isDefault)
    #expect(engine.resetPaletteSettings().didChangePersistedState == false)

    // Select palette & adjust controls
    #expect(engine.selectPalette(.abyssalOcean).didChangePersistedState == true)
    #expect(engine.selectPalette(.abyssalOcean).didChangePersistedState == false)
    #expect(engine.setPaletteDensity(2.5).didChangePersistedState == true)
    #expect(engine.setColoringMode(.banded).didChangePersistedState == true)
    #expect(engine.setInteriorStyle(.tinted).didChangePersistedState == true)
    #expect(engine.setCycleSpeed(2.0).didChangePersistedState == true)

    // Start cycling: does not persist immediately; frame advances do not persist
    let playResult = engine.togglePaletteCycling()
    #expect(engine.state.isCyclingPalette == true)
    #expect(playResult.didChangePersistedState == false)

    let advanceResult = engine.advancePaletteCycle(deltaTime: 0.05)
    #expect(advanceResult.didChangePersistedState == false)
    #expect(abs(engine.state.palette.offset - (0.05 * 0.15 * 2.0)) < 1e-9)

    // Switching fractals shares palette and keeps cycling active
    engine.switchFractal(to: .julia)
    #expect(engine.state.palette.paletteID == .abyssalOcean)
    #expect(engine.state.isCyclingPalette == true)

    // Manual offset drag pauses cycling immediately
    let manualOffsetResult = engine.setPaletteOffset(0.6)
    #expect(engine.state.isCyclingPalette == false)
    #expect(abs(engine.state.palette.offset - 0.6) < 1e-9)
    #expect(manualOffsetResult.didChangePersistedState == true)

    // Advancing while paused is a no-op
    #expect(engine.advancePaletteCycle(deltaTime: 0.05).didChangePersistedState == false)
    #expect(abs(engine.state.palette.offset - 0.6) < 1e-9)

    // Pausing after playing persists the stopped offset
    engine.setPaletteCycling(true)
    engine.advancePaletteCycle(deltaTime: 0.05)
    let pauseResult = engine.togglePaletteCycling()
    #expect(engine.state.isCyclingPalette == false)
    #expect(pauseResult.didChangePersistedState == true)

    // Reset View keeps chosen palette settings
    engine.zoom(factor: 4.0, anchor: Point2D(x: 200, y: 200), viewportSize: Size2D(width: 400, height: 400))
    engine.endGesture()
    engine.resetView()
    #expect(engine.state.palette.paletteID == .abyssalOcean)
    #expect(engine.state.palette.coloringMode == .banded)

    // Compact sheet mutual exclusion between Controls and Palette bar
    engine.setControlsOpen(true, isCompactSheet: true)
    #expect(engine.state.isControlsOpen == true)
    engine.togglePaletteBar(isCompactSheet: true)
    #expect(engine.state.isPaletteBarOpen == true)
    #expect(engine.state.isControlsOpen == false)
    engine.toggleControls(isCompactSheet: true)
    #expect(engine.state.isControlsOpen == true)
    #expect(engine.state.isPaletteBarOpen == false)

    // Reset colour restores defaults and pauses cycling
    engine.setPaletteCycling(true)
    let resetResult = engine.resetPaletteSettings()
    #expect(resetResult.didChangePersistedState == true)
    #expect(engine.state.palette == .default)
    #expect(engine.state.isCyclingPalette == false)
  }

  @Test("Persistence round-trips palette settings and resets session flags")
  func persistenceRoundTrip() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("fractalis-palette-tests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let store = ExplorerStateStore(fileURL: tempDir.appendingPathComponent("explorer-state.json"))
    let customPalette = PaletteSettings(
      paletteID: .goldenHour,
      offset: 0.35,
      density: 3.2,
      coloringMode: .banded,
      interiorStyle: .white,
      cycleSpeed: 2.4
    )
    let saved = ExplorerState(
      palette: customPalette,
      isCyclingPalette: true,
      isPaletteBarOpen: true
    )

    try store.save(saved)
    let restored = store.load()
    #expect(restored.palette == customPalette)
    #expect(restored.isCyclingPalette == false)
    #expect(restored.isPaletteBarOpen == false)
  }

  @Test("Decodes legacy state without palette key and clamps invalid palette JSON")
  func legacyAndInvalidJSONFallback() throws {
    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("fractalis-palette-legacy-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

    let url = tempDir.appendingPathComponent("explorer-state.json")
    let store = ExplorerStateStore(fileURL: url)

    let legacyJSON = """
      {
        "activeFractal": "mandelbrot",
        "isControlsOpen": false,
        "iterationMode": "auto",
        "juliaImag": 0.186,
        "juliaReal": -0.745,
        "juliaHistory": [],
        "juliaView": { "centerImag": { "hi": 0, "lo": 0 }, "centerReal": { "hi": 0, "lo": 0 }, "zoom": 1 },
        "mandelbrotHistory": [],
        "mandelbrotView": { "centerImag": { "hi": 0, "lo": 0 }, "centerReal": { "hi": -0.5, "lo": 0 }, "zoom": 1 },
        "manualIterations": 256
      }
      """
    try Data(legacyJSON.utf8).write(to: url)
    #expect(store.load().palette == .default)

    let invalidPaletteJSON = """
      {
        "paletteID": "doesNotExist",
        "offset": -0.2,
        "density": 99.0,
        "coloringMode": "unknown",
        "interiorStyle": "unknown",
        "cycleSpeed": 0.01
      }
      """
    let decodedPalette = try JSONDecoder().decode(PaletteSettings.self, from: Data(invalidPaletteJSON.utf8))
    #expect(decodedPalette.paletteID == .nebula)
    #expect(abs(decodedPalette.offset - 0.8) < 1e-9)
    #expect(decodedPalette.density == 8.0)
    #expect(decodedPalette.coloringMode == .smooth)
    #expect(decodedPalette.interiorStyle == .black)
    #expect(decodedPalette.cycleSpeed == 0.2)
  }
}
