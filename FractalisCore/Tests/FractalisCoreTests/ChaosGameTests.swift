import Foundation
import Testing

@testable import FractalisCore

@Suite("Chaos game (Markov-chain) fractals")
struct ChaosGameTests {
  private let viewportSize = Size2D(width: 800, height: 600)

  @Test("AffineTransform2D clamps out-of-range and non-finite inputs")
  func affineTransformClamping() {
    let clamped = AffineTransform2D(
      id: "f1",
      name: "Extreme",
      a: 9.0,
      b: -9.0,
      c: .nan,
      d: .infinity,
      e: 99.0,
      f: -99.0,
      weight: -5.0
    )
    #expect(clamped.a == AffineTransform2D.linearRange.upperBound)
    #expect(clamped.b == AffineTransform2D.linearRange.lowerBound)
    #expect(clamped.c == 0.0)
    #expect(clamped.d == 0.0)
    #expect(clamped.e == AffineTransform2D.translationRange.upperBound)
    #expect(clamped.f == AffineTransform2D.translationRange.lowerBound)
    #expect(clamped.weight == AffineTransform2D.weightRange.lowerBound)
  }

  @Test("AffineTransform2D geometric decomposition round-trips losslessly for every curated preset")
  func geometricDecompositionRoundTrip() {
    for preset in ChaosPreset.curated {
      for rule in preset.transforms {
        let geo = rule.decomposedGeometry
        let rebuilt = rule.applying(geometry: geo)
        #expect(abs(rebuilt.a - rule.a) < 1e-9)
        #expect(abs(rebuilt.b - rule.b) < 1e-9)
        #expect(abs(rebuilt.c - rule.c) < 1e-9)
        #expect(abs(rebuilt.d - rule.d) < 1e-9)
        #expect(abs(rebuilt.e - rule.e) < 1e-9)
        #expect(abs(rebuilt.f - rule.f) < 1e-9)
        #expect(rebuilt.weight == rule.weight)
      }
    }
  }

  @Test("Copy-frame shift, rotate, scale, and shear preserve mapped reference center")
  func copyFrameDirectManipulationInvariants() {
    let preset = ChaosPreset.preset(for: .barnsleyFern)
    let rule = preset.transforms[1]
    let ref = preset.refCenter
    let originalCenter = rule.mapPoint(ref)

    let shifted = rule.shifted(dx: 0.5, dy: -0.25)
    let shiftedCenter = shifted.mapPoint(ref)
    #expect(abs(shiftedCenter.x - (originalCenter.x + 0.5)) < 1e-9)
    #expect(abs(shiftedCenter.y - (originalCenter.y - 0.25)) < 1e-9)

    let rotated = rule.rotated(by: .pi / 6.0, refCenter: ref)
    let rotatedCenter = rotated.mapPoint(ref)
    #expect(abs(rotatedCenter.x - originalCenter.x) < 1e-9)
    #expect(abs(rotatedCenter.y - originalCenter.y) < 1e-9)

    let scaled = rule.scaled(by: 0.8, refCenter: ref)
    let scaledCenter = scaled.mapPoint(ref)
    #expect(abs(scaledCenter.x - originalCenter.x) < 1e-9)
    #expect(abs(scaledCenter.y - originalCenter.y) < 1e-9)
    #expect(abs(scaled.determinant) < abs(rule.determinant))

    let sheared = rule.sheared(to: 0.35, refCenter: ref)
    let shearedCenter = sheared.mapPoint(ref)
    #expect(abs(shearedCenter.x - originalCenter.x) < 1e-9)
    #expect(abs(shearedCenter.y - originalCenter.y) < 1e-9)
    #expect(abs(sheared.decomposedGeometry.shear - 0.35) < 1e-9)

    // Invalid scale factor leaves transform unchanged
    #expect(rule.scaled(by: -1.0, refCenter: ref) == rule)
    #expect(rule.scaled(by: .nan, refCenter: ref) == rule)
  }

  @Test("Randomizer generates deterministic contractive 3-5 rule fractals auto-framed near origin")
  func randomizerDeterminismAndBounds() {
    let first = ChaosPreset.generateRandom(seed: 42)
    let second = ChaosPreset.generateRandom(seed: 42)
    #expect(first == second)
    #expect((3...5).contains(first.count))

    for rule in first {
      #expect(abs(rule.determinant) < 1.0)
      #expect(rule.weight >= 0.08)
    }

    // Also exercise seed == 0 branch and unseeded call
    let zeroSeed = ChaosPreset.generateRandom(seed: 0)
    #expect((3...5).contains(zeroSeed.count))
    let randomOne = ChaosPreset.generateRandom()
    #expect((3...5).contains(randomOne.count))
  }

  @Test("ChaosSettings clamping, probability normalization, and point count formatting")
  func chaosSettingsValidationAndFormatting() {
    let settings = ChaosSettings(
      presetID: .sierpinskiTriangle,
      transforms: [ChaosPreset.curated[0].transforms[0]],
      selectedTransformIndex: 99,
      pointBudget: 73_000,
      coloringMode: .byTransform
    )
    // Fewer than minTransforms falls back to preset defaults
    #expect(settings.transforms.count == 3)
    #expect(settings.selectedTransformIndex == 2)
    #expect(settings.pointBudget == 50_000)
    #expect(settings.canAddTransform)
    #expect(settings.canRemoveTransform)
    #expect(settings.coloringMode.displayName == "By Transform")
    #expect(ChaosColoringMode.density.displayName == "Density")

    let probs = settings.normalizedProbabilities
    #expect(abs(probs.reduce(0.0, +) - 1.0) < 1e-9)

    #expect(ChaosSettings.clampPointBudget(10) == 50_000)
    #expect(ChaosSettings.clampPointBudget(9_999_999) == 2_000_000)
    #expect(ChaosSettings.formatPointCount(500_000) == "500k")
    #expect(ChaosSettings.formatPointCount(1_500_000) == "1.5M")
    #expect(ChaosSettings.formatPointCount(-10) == "0k")
  }

  @Test("Chaos world <-> screen projection round-trips cleanly at 1x and 100x zoom")
  func chaosWorldScreenRoundTrip() {
    let fern = ChaosPreset.preset(for: .barnsleyFern)
    let zoomed = ViewportState(centerReal: DoubleFloat(0.35), centerImag: DoubleFloat(-0.2), zoom: 100.0)
    let sampleWorld = Point2D(x: 1.25, y: 4.8)

    for viewport in [ViewportState.defaultChaos, zoomed] {
      let screen = FractalMath.chaosWorldToScreen(
        worldPoint: sampleWorld,
        preset: fern,
        viewport: viewport,
        viewportSize: viewportSize
      )
      let back = FractalMath.chaosScreenToWorld(
        screenPoint: screen,
        preset: fern,
        viewport: viewport,
        viewportSize: viewportSize
      )
      #expect(abs(back.x - sampleWorld.x) < 1e-6)
      #expect(abs(back.y - sampleWorld.y) < 1e-6)
    }
  }

  @Test("ExplorerEngine manages Chaos presets, add/remove bounds, reset, and randomize")
  func explorerEngineChaosPresetsAndRules() {
    var engine = ExplorerEngine()
    engine.switchFractal(to: .chaos)
    #expect(engine.state.activeFractal == .chaos)
    #expect(FractalKind.chaos.displayName == "Chaos")
    let chaosOrbitRequest = ReferenceOrbitRequest(
      fractal: .chaos,
      centerReal: BigFloat(0),
      centerImag: BigFloat(0),
      juliaReal: BigFloat(0),
      juliaImag: BigFloat(0),
      scalePerPixel: BigFloat(0.005),
      viewportSize: viewportSize,
      maxIterations: 100,
      precisionBits: BigFloat.defaultPrecisionBits
    )
    #expect(ReferenceOrbit.compute(request: chaosOrbitRequest) == nil)

    // Zooming in Chaos clamps at 10,000x
    let center = Point2D(x: 400, y: 300)
    engine.zoom(factor: 1_000_000.0, anchor: center, viewportSize: viewportSize, pushHistoryImmediately: true)
    #expect(abs(engine.state.chaosView.zoom - ChaosSettings.maxZoom) < 1e-6)
    #expect(engine.state.canStepBack)

    // Selecting Custom Sandbox enables Edit Frames and resets view while pushing history
    engine.selectChaosPreset(.customSandbox)
    #expect(engine.state.chaos.presetID == .customSandbox)
    #expect(engine.state.isEditingChaosFrames)
    #expect(engine.state.chaosView == .defaultChaos)

    // Add up to 8 transforms, then refuse a 9th
    while engine.state.chaos.transforms.count < ChaosSettings.maxTransforms {
      #expect(engine.addChaosTransform().didChangePersistedState)
    }
    #expect(!engine.addChaosTransform().didChangePersistedState)
    #expect(!engine.state.chaos.canAddTransform)

    // Remove down to 2 transforms, then refuse removing further
    while engine.state.chaos.transforms.count > ChaosSettings.minTransforms {
      #expect(engine.removeSelectedChaosTransform().didChangePersistedState)
    }
    #expect(!engine.removeSelectedChaosTransform().didChangePersistedState)
    #expect(!engine.state.chaos.canRemoveTransform)
    #expect(engine.state.chaos.transforms.map(\.id) == ["f1", "f2"])

    // Reset preset restores curated rules
    engine.resetChaosPreset()
    #expect(engine.state.chaos.transforms.count == 3)
  }

  @Test("ExplorerEngine manages Chaos randomizer, coloring, budget, rule edits, and playback")
  func explorerEngineChaosPlaybackAndEdits() {
    var engine = ExplorerEngine()
    engine.switchFractal(to: .chaos)

    let tokenBefore = engine.state.chaosReplayToken
    engine.randomizeChaosFractal(seed: 123)
    #expect(engine.state.chaos.presetID == .customSandbox)
    #expect((3...5).contains(engine.state.chaos.transforms.count))
    #expect(engine.state.chaosReplayToken == tokenBefore &+ 1)

    #expect(engine.setChaosColoringMode(.byTransform).didChangePersistedState)
    #expect(!engine.setChaosColoringMode(.byTransform).didChangePersistedState)
    #expect(engine.setChaosPointBudget(1_000_000).didChangePersistedState)
    #expect(!engine.setChaosPointBudget(1_000_000).didChangePersistedState)
    #expect(engine.setChaosPointBudget(250_000).didChangePersistedState)

    engine.selectChaosTransform(at: 1)
    #expect(engine.state.chaos.selectedTransformIndex == 1)
    engine.selectChaosTransform(at: 99)
    #expect(engine.state.chaos.selectedTransformIndex == 1)

    let shifted = engine.state.chaos.selectedTransform.shifted(dx: 0.1, dy: -0.1)
    #expect(engine.updateChaosTransform(at: 1, transform: shifted).didChangePersistedState)
    #expect(!engine.updateChaosTransform(at: 1, transform: shifted).didChangePersistedState)
    #expect(!engine.updateChaosTransform(at: 99, transform: shifted).didChangePersistedState)

    engine.toggleChaosPlaying()
    #expect(!engine.state.isChaosPlaying)
    engine.setChaosPlaying(true)
    #expect(engine.state.isChaosPlaying)
    let replayToken = engine.state.chaosReplayToken
    engine.replayChaos()
    #expect(engine.state.chaosReplayToken == replayToken &+ 1)

    engine.toggleEditingChaosFrames()
    #expect(engine.state.isEditingChaosFrames)
    engine.toggleEditingChaosFrames()
    #expect(!engine.state.isEditingChaosFrames)
  }

  @Test("ExplorerState JSON decoding stays backward compatible with pre-Chaos saves")
  func backwardCompatiblePersistence() throws {
    let legacyJSON = """
      {
        "activeFractal": "mandelbrot",
        "mandelbrotView": { "centerRealDecimal": "-0.5", "centerImagDecimal": "0", "log10Zoom": 0.0 },
        "juliaView": { "centerRealDecimal": "0", "centerImagDecimal": "0", "log10Zoom": 0.0 },
        "mandelbrotHistory": [],
        "juliaHistory": [],
        "iterationMode": "auto",
        "manualIterations": 250,
        "juliaReal": -0.8,
        "juliaImag": 0.156,
        "isControlsOpen": false
      }
      """
    let decoded = try JSONDecoder().decode(ExplorerState.self, from: Data(legacyJSON.utf8))
    #expect(decoded.chaos == .default)
    #expect(decoded.chaosView == .defaultChaos)
    #expect(decoded.chaosHistory.isEmpty)
    #expect(decoded.isChaosPlaying)
    #expect(!decoded.isEditingChaosFrames)

    // Full round-trip preserves Chaos settings and resets session-only flags
    var custom = decoded
    custom.activeFractal = .chaos
    custom.chaos.presetID = .mapleLeaf
    custom.chaos.pointBudget = 1_200_000
    custom.chaos.coloringMode = .byTransform
    custom.isEditingChaosFrames = true
    let encoded = try JSONEncoder().encode(custom)
    let roundTripped = try JSONDecoder().decode(ExplorerState.self, from: encoded)
    #expect(roundTripped.activeFractal == .chaos)
    #expect(roundTripped.chaos.presetID == .mapleLeaf)
    #expect(roundTripped.chaos.pointBudget == 1_200_000)
    #expect(roundTripped.chaos.coloringMode == .byTransform)
    #expect(!roundTripped.isEditingChaosFrames)
  }
}
