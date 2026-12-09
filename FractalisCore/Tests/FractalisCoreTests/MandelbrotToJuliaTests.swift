import Foundation
import Testing

@testable import FractalisCore

@Suite("Mandelbrot to Julia linked mode")
struct MandelbrotToJuliaTests {
  private let viewportSize = Size2D(width: 800, height: 600)

  @Test("Arbitrary-precision screen <-> complex projection round-trips accurately at 1x and 1e400x")
  func screenComplexBigFloatRoundTrip() {
    let shallowPoint = Point2D(x: 520, y: 190)
    let shallowComplex = FractalMath.screenToComplexBigFloat(
      point: shallowPoint,
      viewportSize: viewportSize,
      viewport: .defaultMandelbrot
    )
    let shallowBack = FractalMath.complexToScreenPoint(
      point: shallowComplex,
      viewportSize: viewportSize,
      viewport: .defaultMandelbrot
    )
    #expect(abs(shallowBack.x - shallowPoint.x) < 1e-4)
    #expect(abs(shallowBack.y - shallowPoint.y) < 1e-4)

    // Extreme 1e400x deep zoom round-trip (far beyond IEEE-754 Double)
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: 400.0)
    let deepViewport = ViewportState(
      centerRealBig: BigFloat(-0.7436438870371587, precisionBits: bits),
      centerImagBig: BigFloat(0.13182590420531197, precisionBits: bits),
      log10Zoom: 400.0
    )
    let deepScreen = Point2D(x: 312.5, y: 418.25)
    let deepComplex = FractalMath.screenToComplexBigFloat(
      point: deepScreen,
      viewportSize: viewportSize,
      viewport: deepViewport
    )
    let deepBack = FractalMath.complexToScreenPoint(
      point: deepComplex,
      viewportSize: viewportSize,
      viewport: deepViewport
    )
    #expect(abs(deepBack.x - deepScreen.x) < 1e-2)
    #expect(abs(deepBack.y - deepScreen.y) < 1e-2)
  }

  @Test("Clamped linked point preserves interior coordinates and clamps off-screen coordinates")
  func clampedLinkedPointBehaviour() {
    let inside = ComplexBigPoint(real: BigFloat(-0.745), imag: BigFloat(0.186))
    let insideResult = FractalMath.clampedLinkedPoint(
      inside,
      viewportSize: viewportSize,
      viewport: .defaultMandelbrot
    )
    #expect(!insideResult.wasClamped)
    #expect(insideResult.point == inside)

    // Off-screen far right clamps gently to width - 28 pt
    let outside = ComplexBigPoint(real: BigFloat(3.5), imag: BigFloat(3.5))
    let clamped = FractalMath.clampedLinkedPoint(
      outside,
      viewportSize: viewportSize,
      viewport: .defaultMandelbrot,
      inset: 28.0
    )
    #expect(clamped.wasClamped)
    let projected = FractalMath.complexToScreenPoint(
      point: clamped.point,
      viewportSize: viewportSize,
      viewport: .defaultMandelbrot
    )
    #expect(abs(projected.x - (viewportSize.width - 28.0)) < 1e-2)
    #expect(abs(projected.y - 28.0) < 1e-2)

    // Tiny viewport safely skips clamping
    let tiny = FractalMath.clampedLinkedPoint(
      outside,
      viewportSize: Size2D(width: 20, height: 20),
      viewport: .defaultMandelbrot
    )
    #expect(!tiny.wasClamped)
  }

  @Test("Compact complex formatter displays signed real and imaginary components cleanly")
  func compactComplexFormatting() {
    #expect(FractalMath.formatCompactComplex(real: -0.745, imag: 0.186) == "-0.745 + 0.186i")
    #expect(FractalMath.formatCompactComplex(real: 0.285, imag: -0.01) == "+0.285 - 0.010i")
    #expect(FractalMath.formatCompactComplex(real: 0.0, imag: 0.0) == "+0.000 + 0.000i")
  }

  @Test("Linked mode activation, scrubbing, pan clamping, and full-precision promotion work end-to-end")
  func linkedModeLifecycle() throws {
    var engine = ExplorerEngine()
    engine.togglePureCanvas()
    #expect(engine.state.isPureCanvas)

    // Toggling on while default Seahorse preset (-0.745, +0.186) is visible places reticle right on it
    let activate = engine.toggleMandelbrotToJulia(viewportSize: viewportSize)
    #expect(!activate.didChangePersistedState)
    #expect(engine.state.isMandelbrotToJuliaActive)
    #expect(!engine.state.isPureCanvas)
    #expect(abs(engine.state.linkedJuliaReal - (-0.745)) < 1e-9)
    #expect(abs(engine.state.linkedJuliaImag - 0.186) < 1e-9)

    // Scrubbing reticle updates linked coordinate without persisting
    let scrub = engine.setLinkedJuliaPoint(at: Point2D(x: 400, y: 300), viewportSize: viewportSize)
    #expect(!scrub.didChangePersistedState)
    #expect(abs(engine.state.linkedJuliaReal - (-0.5)) < 1e-6)
    #expect(abs(engine.state.linkedJuliaImag) < 1e-6)

    // Panning far away gently clamps the reticle inside screen so it is never lost
    engine.beginGesture()
    engine.pan(deltaX: 600, deltaY: 0, viewportSize: viewportSize)
    engine.endGesture()
    let reticlePos = FractalMath.complexToScreenPoint(
      point: ComplexBigPoint(real: engine.state.linkedJuliaRealBig, imag: engine.state.linkedJuliaImagBig),
      viewportSize: viewportSize,
      viewport: engine.state.mandelbrotView
    )
    #expect(reticlePos.x >= 27.0 && reticlePos.x <= viewportSize.width - 27.0)

    // Deep zoom activation spawns at viewport center when existing Julia constant is off-screen
    engine.setMandelbrotToJuliaActive(false, viewportSize: viewportSize)
    let deepBits = BigFloat.requiredPrecisionBits(forLog10Zoom: 60.0)
    let deepRe = try #require(
      BigFloat(decimalString: "-0.74364388703715870475219150611477412345678901234567", precisionBits: deepBits)
    )
    let deepIm = try #require(
      BigFloat(decimalString: "+0.13182590420531197049313205638513912345678901234567", precisionBits: deepBits)
    )
    engine.state.mandelbrotView = ViewportState(centerRealBig: deepRe, centerImagBig: deepIm, log10Zoom: 60.0)
    engine.state.juliaView = ViewportState(centerReal: DoubleFloat(0.2), centerImag: DoubleFloat(-0.1), zoom: 3.0)
    engine.toggleMandelbrotToJulia(viewportSize: viewportSize)
    #expect(engine.state.linkedJuliaRealBig == engine.state.mandelbrotView.centerRealBig)

    // Promote to full-screen Julia preserves full arbitrary precision and pushes prior Julia view to history
    let promote = engine.openLinkedJuliaFullScreen()
    #expect(promote.didChangePersistedState)
    #expect(engine.state.activeFractal == .julia)
    #expect(!engine.state.isMandelbrotToJuliaActive)
    #expect(engine.state.juliaView == .defaultJulia)
    #expect(engine.state.juliaHistory.count == 1)
    #expect(
      engine.state.juliaRealBig.toDecimalString(fractionalDigits: 48)
        == deepRe.toDecimalString(fractionalDigits: 48)
    )

    // Toggling linked mode while on Julia is safely a no-op
    engine.toggleMandelbrotToJulia(viewportSize: viewportSize)
    #expect(!engine.state.isMandelbrotToJuliaActive)
  }

  @Test("Switching to Julia disables linked mode and persistence keeps linked mode session-only")
  func switchAndSessionPersistence() throws {
    var engine = ExplorerEngine()
    engine.toggleMandelbrotToJulia(viewportSize: viewportSize)
    #expect(engine.state.isMandelbrotToJuliaActive)

    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("fractalis-linked-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let store = ExplorerStateStore(fileURL: tempDir.appendingPathComponent("explorer-state.json"))
    try store.save(engine.state)
    let restored = store.load()
    #expect(!restored.isMandelbrotToJuliaActive)

    engine.switchFractal(to: .julia)
    #expect(!engine.state.isMandelbrotToJuliaActive)
  }

  @Test("clampLinkedJuliaPointIfNeeded returns false without mutating when reticle is already visible")
  func clampLinkedJuliaNoOpRegression() {
    let landscapeSplit = Size2D(width: 426, height: 393)
    var engine = ExplorerEngine()
    let clampedInactive = engine.clampLinkedJuliaPointIfNeeded(viewportSize: landscapeSplit)
    #expect(!clampedInactive)

    engine.toggleMandelbrotToJulia(viewportSize: landscapeSplit)
    engine.setLinkedJuliaPoint(at: Point2D(x: 210, y: 190), viewportSize: landscapeSplit)
    let before = engine.state
    let clampedInside = engine.clampLinkedJuliaPointIfNeeded(viewportSize: landscapeSplit)
    #expect(!clampedInside)
    #expect(engine.state == before)

    // Move viewport far away directly (simulating layout resize) so reticle is off-screen
    engine.state.mandelbrotView = ViewportState(centerReal: DoubleFloat(2.5), centerImag: DoubleFloat(0.0), zoom: 10.0)
    let clampedOutside = engine.clampLinkedJuliaPointIfNeeded(viewportSize: landscapeSplit)
    #expect(clampedOutside)
    // Immediately clamping again is a clean no-op
    let clampedAgain = engine.clampLinkedJuliaPointIfNeeded(viewportSize: landscapeSplit)
    #expect(!clampedAgain)
  }

  @Test("Re-entering linked Julia mode after full-screen Julia continues updating coordinates on cursor moves")
  func linkedJuliaRoundTripAfterFullScreenJulia() {
    let landscapeSplit = Size2D(width: 426, height: 393)
    var engine = ExplorerEngine()
    engine.state.mandelbrotView = ViewportState(
      centerReal: DoubleFloat(-0.55),
      centerImag: DoubleFloat(0.49),
      zoom: 28.7
    )

    // 1. Open linked Julia in landscape and move cursor
    engine.toggleMandelbrotToJulia(viewportSize: landscapeSplit)
    #expect(engine.state.isMandelbrotToJuliaActive)
    engine.setLinkedJuliaPoint(at: Point2D(x: 120, y: 200), viewportSize: landscapeSplit)
    let firstReal = engine.state.linkedJuliaRealBig
    let firstImag = engine.state.linkedJuliaImagBig

    // 2. Promote to full-screen Julia
    engine.openLinkedJuliaFullScreen()
    #expect(engine.state.activeFractal == .julia)
    #expect(!engine.state.isMandelbrotToJuliaActive)

    // 3. Return to Mandelbrot and re-enable linked Julia mode
    engine.switchFractal(to: .mandelbrot)
    engine.toggleMandelbrotToJulia(viewportSize: landscapeSplit)
    #expect(engine.state.isMandelbrotToJuliaActive)
    #expect(engine.state.linkedJuliaRealBig == firstReal)
    #expect(engine.state.linkedJuliaImagBig == firstImag)

    // 4. Move cursor to a new location and verify linked Julia coordinates update
    engine.setLinkedJuliaPoint(at: Point2D(x: 310, y: 110), viewportSize: landscapeSplit)
    #expect(engine.state.linkedJuliaRealBig != firstReal)
    #expect(engine.state.linkedJuliaImagBig != firstImag)
    #expect(abs(engine.state.linkedJuliaReal - firstReal.doubleValue) > 0.01)
    #expect(abs(engine.state.linkedJuliaImag - firstImag.doubleValue) > 0.01)
  }
}
