import Testing

@testable import FractalisCore

@Suite("ExplorerEngine behaviour")
struct ExplorerEngineTests {
  private let viewportSize = Size2D(width: 800, height: 600)

  @Test("Independent Mandelbrot and Julia views and histories are preserved on switch")
  func independentFractalViewsAndHistories() {
    var engine = ExplorerEngine()
    #expect(engine.state.activeFractal == .mandelbrot)
    #expect(!engine.state.canStepBack)

    // Zoom into Mandelbrot
    engine.doubleTapZoom(at: Point2D(x: 300, y: 250), viewportSize: viewportSize)
    let zoomedMandel = engine.state.mandelbrotView
    #expect(zoomedMandel.zoom == 2.0)
    #expect(engine.state.canStepBack)

    // Switch to Julia: starts at default Julia view with empty history
    engine.switchFractal(to: .julia)
    #expect(engine.state.activeFractal == .julia)
    #expect(engine.state.activeViewport == .defaultJulia)
    #expect(!engine.state.canStepBack)

    // Pan Julia
    engine.beginGesture()
    engine.pan(deltaX: 80, deltaY: -40, viewportSize: viewportSize)
    engine.endGesture()
    let pannedJulia = engine.state.juliaView
    #expect(pannedJulia != .defaultJulia)
    #expect(engine.state.canStepBack)

    // Switch back to Mandelbrot: exact zoomed coordinates and history restored
    engine.switchFractal(to: .mandelbrot)
    #expect(engine.state.activeViewport == zoomedMandel)
    #expect(engine.state.mandelbrotHistory.count == 1)

    // Switch back to Julia: panned Julia view still intact
    engine.switchFractal(to: .julia)
    #expect(engine.state.activeViewport == pannedJulia)
  }

  @Test("Gesture pushes one history snapshot at gesture end and caps history at 20 entries")
  func historySnapshotsAndCap() {
    var engine = ExplorerEngine()

    // One multi-frame pan gesture creates only 1 snapshot
    engine.beginGesture()
    engine.pan(deltaX: 10, deltaY: 5, viewportSize: viewportSize)
    engine.pan(deltaX: 30, deltaY: 15, viewportSize: viewportSize)
    engine.pan(deltaX: 60, deltaY: 25, viewportSize: viewportSize)
    let endResult = engine.endGesture()
    #expect(endResult.didChangePersistedState)
    #expect(engine.state.activeHistory.count == 1)

    // Push 25 more distinct views -> capped cleanly at 20
    for _ in 0..<25 {
      engine.keyboardZoom(zoomIn: true, viewportSize: viewportSize)
    }
    #expect(engine.state.activeHistory.count == FractalMath.maxHistoryEntries)

    // Step Back works down to empty, then no-ops gracefully
    for _ in 0..<FractalMath.maxHistoryEntries {
      let res = engine.stepBack()
      #expect(res.didChangePersistedState)
    }
    #expect(!engine.state.canStepBack)
    let emptyStep = engine.stepBack()
    #expect(!emptyStep.didChangePersistedState)
  }

  @Test("Reset view pushes previous view onto history and restores default")
  func resetViewPushesHistory() {
    var engine = ExplorerEngine()
    // Resetting while already default is a no-op
    #expect(!engine.resetView().didChangePersistedState)

    engine.doubleTapZoom(at: Point2D(x: 400, y: 300), viewportSize: viewportSize)
    let beforeReset = engine.state.activeViewport
    #expect(engine.resetView().didChangePersistedState)
    #expect(engine.state.activeViewport == .defaultMandelbrot)
    #expect(engine.state.activeHistory.last == beforeReset)
  }

  @Test("Explore Julia here transfers full-precision center, resets Julia, and closes Controls")
  func exploreJuliaHereFlow() {
    let targetMandel = ViewportState(
      centerReal: DoubleFloat(-0.7436438),
      centerImag: DoubleFloat(0.1318259),
      zoom: 4_280.0
    )
    let customJuliaView = ViewportState(
      centerReal: DoubleFloat(0.3),
      centerImag: DoubleFloat(-0.2),
      zoom: 5.0
    )
    var engine = ExplorerEngine(
      state: ExplorerState(
        activeFractal: .mandelbrot,
        mandelbrotView: targetMandel,
        juliaView: customJuliaView,
        isControlsOpen: true
      )
    )

    engine.exploreJuliaHere()

    #expect(engine.state.activeFractal == .julia)
    #expect(engine.state.isControlsOpen == false)
    #expect(engine.state.juliaView == .defaultJulia)
    #expect(engine.state.juliaHistory == [customJuliaView])
    #expect(abs(engine.state.juliaReal - (-0.7436438)) < 1e-12)
    #expect(abs(engine.state.juliaImag - 0.1318259) < 1e-12)
    #expect(engine.state.matchingJuliaPreset == nil)
  }

  @Test("Explore Julia here clamps Mandelbrot centers outside [-2, +2]")
  func exploreJuliaHereClamping() {
    var engine = ExplorerEngine(
      state: ExplorerState(
        activeFractal: .mandelbrot,
        mandelbrotView: ViewportState(centerReal: DoubleFloat(-3.5), centerImag: DoubleFloat(2.8), zoom: 1.0),
        isControlsOpen: true
      )
    )

    engine.exploreJuliaHere()
    #expect(engine.state.juliaReal == -2.0)
    #expect(engine.state.juliaImag == 2.0)
    #expect(engine.state.activeFractal == .julia)
    #expect(engine.state.isControlsOpen == false)
  }

  @Test("Julia presets, manual slider overrides, and clipboard paste work cleanly")
  func juliaPresetsAndPaste() {
    var engine = ExplorerEngine()
    #expect(engine.state.matchingJuliaPreset == JuliaPreset.defaultPreset)

    let rabbit = JuliaPreset.curated[1]
    engine.selectJuliaPreset(rabbit)
    #expect(engine.state.matchingJuliaPreset == rabbit)
    #expect(engine.state.juliaReal == -0.123)
    #expect(engine.state.juliaImag == 0.745)

    // Dragging slider away clears preset highlight
    engine.setJuliaReal(-0.5)
    #expect(engine.state.matchingJuliaPreset == nil)

    // Copy & Paste flow
    engine.doubleTapZoom(at: Point2D(x: 200, y: 200), viewportSize: viewportSize)
    let copied = engine.clipboardCoordinatesString()
    let didPasteValid = engine.pasteJuliaConstant(from: copied)
    #expect(didPasteValid)
    #expect(abs(engine.state.juliaReal - engine.state.activeViewport.centerReal.doubleValue) < 1e-3)

    // Invalid paste leaves parameters untouched
    let beforeRe = engine.state.juliaReal
    let beforeIm = engine.state.juliaImag
    let didPasteInvalid = engine.pasteJuliaConstant(from: "not coordinates")
    #expect(!didPasteInvalid)
    #expect(engine.state.juliaReal == beforeRe)
    #expect(engine.state.juliaImag == beforeIm)
  }

  @Test("Iterations controls, Pure Canvas, Controls toggle, and incremental pan behave as specified")
  func controlsAndPureCanvas() {
    var engine = ExplorerEngine()
    #expect(engine.state.activeIterations == 200)

    engine.setIterationMode(.manual)
    engine.setManualIterations(1020)
    #expect(engine.state.activeIterations == 1020)

    engine.setManualIterations(2_500_000)
    #expect(engine.state.manualIterations == 1_000_000)

    engine.setManualIterations(5)
    #expect(engine.state.manualIterations == 50)

    let pureRes = engine.togglePureCanvas()
    #expect(engine.state.isPureCanvas)
    #expect(!pureRes.didChangePersistedState)

    engine.toggleControls()
    #expect(engine.state.isControlsOpen)
    engine.setControlsOpen(false)
    #expect(!engine.state.isControlsOpen)

    engine.incrementalPan(deltaX: 40, deltaY: -20, viewportSize: viewportSize)
    engine.endGesture()
    #expect(engine.state.mandelbrotView != .defaultMandelbrot)
    #expect(engine.state.mandelbrotHistory.count == 1)
  }
}
