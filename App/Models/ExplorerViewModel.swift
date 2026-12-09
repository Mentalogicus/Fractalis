import Foundation
import FractalisCore
import Metal
import Observation

#if os(iOS)
  import UIKit
#else
  import AppKit
#endif

enum PasteBadgeState: Equatable {
  case hidden
  case pasted
  case invalid
}

enum CoordinatesBadgeState: Equatable {
  case hidden
  case copied
  case pasted
  case invalid
}

@MainActor
@Observable
final class ExplorerViewModel {
  @ObservationIgnored var engine: ExplorerEngine
  @ObservationIgnored private let store: ExplorerStateStore
  let crashReporting: CrashReportingService

  private(set) var state: ExplorerState
  /// Updated independently during live colour cycling so 60–120fps ticks do not
  /// trigger toolbar or full-screen SwiftUI re-evaluations (preserving touch responsiveness).
  private(set) var livePaletteOffset: Double
  private(set) var isMetalAvailable: Bool
  private(set) var isSharpening = false
  private(set) var deepRenderProgress: Double?
  private(set) var coordinatesBadgeState: CoordinatesBadgeState = .hidden
  private(set) var pasteBadgeState: PasteBadgeState = .hidden
  var diagnosticTestBadgeState: DiagnosticTestBadgeState = .hidden
  var isInteracting = false
  private(set) var viewportSize = Size2D(width: 800, height: 600)
  var renderedChaosPoints = 0
  var highlightedChaosTransformIndex: Int?
  var isChaosInfoSheetPresented = false
  var isChaosLegendVisible = true

  private var coordinatesBadgeTask: Task<Void, Never>?
  private var pasteBadgeTask: Task<Void, Never>?
  var diagnosticBadgeTask: Task<Void, Never>?
  private var zoomAnimationTask: Task<Void, Never>?
  var chaosHighlightTask: Task<Void, Never>?

  init(
    store: ExplorerStateStore = ExplorerStateStore(fileURL: ExplorerStateStore.defaultFileURL()),
    crashReporting: CrashReportingService = CrashReportingService()
  ) {
    self.store = store
    self.crashReporting = crashReporting
    let loaded = store.load()
    self.engine = ExplorerEngine(state: loaded)
    self.state = loaded
    self.livePaletteOffset = loaded.palette.offset
    self.isMetalAvailable = MTLCreateSystemDefaultDevice() != nil
    self.crashReporting.apply(state: loaded)
  }

  var renderSnapshot: RenderSnapshot {
    RenderSnapshot(
      fractal: state.activeFractal,
      viewport: state.activeViewport,
      maxIterations: state.activeIterations,
      juliaRealBig: state.juliaRealBig,
      juliaImagBig: state.juliaImagBig,
      palette: state.palette,
      isCyclingPalette: state.isCyclingPalette,
      isInteracting: isInteracting,
      chaos: state.chaos,
      isChaosPlaying: state.isChaosPlaying,
      chaosReplayToken: state.chaosReplayToken,
      highlightedChaosTransformIndex: highlightedChaosTransformIndex
    )
  }

  var formattedZoom: String {
    FractalMath.formatZoom(log10Zoom: state.activeViewport.log10Zoom)
  }

  var formattedCenterReal: String {
    FractalMath.formatCoordinatePreview(
      state.activeViewport.centerRealBig,
      log10Zoom: state.activeViewport.log10Zoom
    )
  }

  var formattedCenterImag: String {
    FractalMath.formatCoordinatePreview(
      state.activeViewport.centerImagBig,
      log10Zoom: state.activeViewport.log10Zoom
    )
  }

  var formattedJuliaReal: String {
    FractalMath.formatJuliaParameter(state.juliaReal)
  }

  var formattedJuliaImag: String {
    FractalMath.formatJuliaParameter(state.juliaImag)
  }

  var activePalette: FractalPalette {
    state.palette.activePalette
  }

  var formattedPaletteOffset: String {
    PaletteSettings.formatOffset(livePaletteOffset)
  }

  var formattedPaletteDensity: String {
    PaletteSettings.formatDensity(state.palette.density)
  }

  var formattedCycleSpeed: String {
    PaletteSettings.formatCycleSpeed(state.palette.cycleSpeed)
  }

  func markMetalUnavailable() {
    isMetalAvailable = false
  }

  func setSharpening(_ sharpening: Bool) {
    isSharpening = sharpening
  }

  func setDeepRenderProgress(_ progress: Double?) {
    deepRenderProgress = progress
  }

  func updateViewportSize(_ size: Size2D) {
    guard size.width > 0, size.height > 0, size != viewportSize else { return }
    viewportSize = size
    if engine.state.isMandelbrotToJuliaActive && engine.clampLinkedJuliaPointIfNeeded(viewportSize: size) {
      state = engine.state
    }
  }

  func switchFractal(to kind: FractalKind) {
    cancelZoomAnimation()
    apply(engine.switchFractal(to: kind))
    recordDiagnosticBreadcrumb(CrashBreadcrumb(message: "Switch fractal", data: ["to": kind.rawValue]))
  }

  func beginInteractiveGesture() {
    cancelZoomAnimation()
    isInteracting = true
    engine.beginGesture()
  }

  func incrementalPan(deltaX: Double, deltaY: Double, viewportSize: Size2D) {
    isInteracting = true
    apply(engine.incrementalPan(deltaX: deltaX, deltaY: deltaY, viewportSize: viewportSize))
  }

  func interactiveZoom(factor: Double, anchor: Point2D, viewportSize: Size2D) {
    isInteracting = true
    apply(engine.zoom(factor: factor, anchor: anchor, viewportSize: viewportSize, pushHistoryImmediately: false))
  }

  func endInteractiveGesture() {
    isInteracting = false
    apply(engine.endGesture())
  }

  func animatedDoubleTapZoom(at anchor: Point2D, viewportSize: Size2D) {
    cancelZoomAnimation()
    // Push the pre-zoom view cleanly once and animate smoothly over 220 ms (14 steps ~60 fps)
    engine.beginGesture()
    isInteracting = true
    let totalSteps = 14
    let stepFactor = pow(2.0, 1.0 / Double(totalSteps))

    zoomAnimationTask = Task { @MainActor [weak self] in
      for _ in 0..<totalSteps {
        guard !Task.isCancelled, let self else { return }
        let res = self.engine.zoom(
          factor: stepFactor,
          anchor: anchor,
          viewportSize: viewportSize,
          pushHistoryImmediately: false
        )
        self.apply(res)
        try? await Task.sleep(for: .milliseconds(16))
      }
      guard !Task.isCancelled, let self else { return }
      self.isInteracting = false
      self.apply(self.engine.endGesture())
    }
  }

  func keyboardZoom(zoomIn: Bool) {
    cancelZoomAnimation()
    apply(engine.keyboardZoom(zoomIn: zoomIn, viewportSize: viewportSize))
  }

  func stepBack() {
    cancelZoomAnimation()
    let result = engine.stepBack()
    engine.clampLinkedJuliaPointIfNeeded(viewportSize: viewportSize)
    apply(result)
    recordDiagnosticBreadcrumb(CrashBreadcrumb(message: "Step back"))
  }

  func resetView() {
    cancelZoomAnimation()
    let result = engine.resetView()
    engine.clampLinkedJuliaPointIfNeeded(viewportSize: viewportSize)
    apply(result)
    recordDiagnosticBreadcrumb(CrashBreadcrumb(message: "Reset view"))
  }

  func setAutoIterations(_ isAuto: Bool) {
    apply(engine.setIterationMode(isAuto ? .auto : .manual))
  }

  func setManualIterations(_ value: Int, isEditing: Bool) {
    isInteracting = isEditing
    let snapped = FractalMath.snapManualIterations(value)
    apply(engine.setManualIterations(snapped), persist: !isEditing)
  }

  func selectJuliaPreset(_ preset: JuliaPreset) {
    apply(engine.selectJuliaPreset(preset))
  }

  func setJuliaReal(_ value: Double, isEditing: Bool) {
    isInteracting = isEditing
    apply(engine.setJuliaReal(value), persist: !isEditing)
  }

  func setJuliaImag(_ value: Double, isEditing: Bool) {
    isInteracting = isEditing
    apply(engine.setJuliaImag(value), persist: !isEditing)
  }

  func exploreJuliaHere() {
    cancelZoomAnimation()
    apply(engine.exploreJuliaHere())
  }

  func copyCoordinates() {
    let text = engine.clipboardCoordinatesString()
    #if os(iOS)
      UIPasteboard.general.string = text
    #else
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
    #endif

    showCoordinatesBadge(.copied, durationMs: 1500)
  }

  func pasteViewportCoordinates() {
    guard let text = readClipboardText(), engine.pasteViewportCoordinates(from: text) else {
      showCoordinatesBadge(.invalid, durationMs: 2000)
      return
    }

    cancelZoomAnimation()
    engine.clampLinkedJuliaPointIfNeeded(viewportSize: viewportSize)
    state = engine.state
    persistState()
    showCoordinatesBadge(.pasted, durationMs: 1500)
  }

  func pasteJuliaConstant() {
    guard let text = readClipboardText(), engine.pasteJuliaConstant(from: text) else {
      showPasteBadge(.invalid, durationMs: 2000)
      return
    }

    state = engine.state
    persistState()
    showPasteBadge(.pasted, durationMs: 1500)
  }

  func toggleControls(isCompactSheet: Bool = false) {
    apply(engine.toggleControls(isCompactSheet: isCompactSheet))
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(message: "Toggle controls", data: ["open": state.isControlsOpen ? "true" : "false"])
    )
  }

  func setControlsOpen(_ isOpen: Bool, isCompactSheet: Bool = false) {
    apply(engine.setControlsOpen(isOpen, isCompactSheet: isCompactSheet))
  }

  func togglePureCanvas() {
    apply(engine.togglePureCanvas())
  }

  func selectPalette(_ id: FractalPaletteID) {
    apply(engine.selectPalette(id))
    recordDiagnosticBreadcrumb(CrashBreadcrumb(message: "Select palette", data: ["id": id.rawValue]))
  }

  func setPaletteOffset(_ value: Double, isEditing: Bool) {
    apply(engine.setPaletteOffset(value), persist: !isEditing)
  }

  func advancePaletteCycle(deltaTime: Double) -> Double {
    engine.advancePaletteCycle(deltaTime: deltaTime)
    let offset = engine.state.palette.offset
    livePaletteOffset = offset
    return offset
  }

  func setPaletteDensity(_ value: Double, isEditing: Bool) {
    apply(engine.setPaletteDensity(value), persist: !isEditing)
  }

  func setColoringMode(_ mode: ColoringMode) {
    apply(engine.setColoringMode(mode))
  }

  func setInteriorStyle(_ style: InteriorStyle) {
    apply(engine.setInteriorStyle(style))
  }

  func setCycleSpeed(_ value: Double, isEditing: Bool) {
    apply(engine.setCycleSpeed(value), persist: !isEditing)
  }

  func togglePaletteCycling() {
    apply(engine.togglePaletteCycling())
  }

  func togglePaletteBar(isCompactSheet: Bool = false) {
    apply(engine.togglePaletteBar(isCompactSheet: isCompactSheet))
  }

  func setPaletteBarOpen(_ isOpen: Bool, isCompactSheet: Bool = false) {
    apply(engine.setPaletteBarOpen(isOpen, isCompactSheet: isCompactSheet))
  }

  func resetPaletteSettings() {
    apply(engine.resetPaletteSettings())
  }

  func persistState() {
    try? store.save(engine.state)
  }

  private func readClipboardText() -> String? {
    #if os(iOS)
      UIPasteboard.general.string
    #else
      NSPasteboard.general.string(forType: .string)
    #endif
  }

  func apply(_ result: ExplorerTransitionResult, persist: Bool = true) {
    state = engine.state
    livePaletteOffset = engine.state.palette.offset
    crashReporting.apply(state: engine.state)
    if persist && result.didChangePersistedState {
      persistState()
    }
  }

  private func showCoordinatesBadge(_ badge: CoordinatesBadgeState, durationMs: Int) {
    coordinatesBadgeState = badge
    coordinatesBadgeTask?.cancel()
    coordinatesBadgeTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(durationMs))
      guard !Task.isCancelled else { return }
      self?.coordinatesBadgeState = .hidden
    }
  }

  private func showPasteBadge(_ badge: PasteBadgeState, durationMs: Int) {
    pasteBadgeState = badge
    pasteBadgeTask?.cancel()
    pasteBadgeTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(durationMs))
      guard !Task.isCancelled else { return }
      self?.pasteBadgeState = .hidden
    }
  }

  func cancelZoomAnimation() {
    zoomAnimationTask?.cancel()
    zoomAnimationTask = nil
  }
}

extension ExplorerViewModel {
  var linkedJuliaSnapshot: LinkedJuliaSnapshot {
    LinkedJuliaSnapshot(
      juliaRealBig: state.linkedJuliaRealBig,
      juliaImagBig: state.linkedJuliaImagBig,
      palette: state.palette,
      isCyclingPalette: state.isCyclingPalette
    )
  }

  var formattedLinkedJuliaC: String {
    FractalMath.formatCompactComplex(real: state.linkedJuliaReal, imag: state.linkedJuliaImag)
  }

  func linkedReticleScreenPoint(in canvasSize: Size2D) -> Point2D {
    FractalMath.complexToScreenPoint(
      point: ComplexBigPoint(real: state.linkedJuliaRealBig, imag: state.linkedJuliaImagBig),
      viewportSize: canvasSize,
      viewport: state.mandelbrotView
    )
  }

  func toggleMandelbrotToJulia() {
    apply(engine.toggleMandelbrotToJulia(viewportSize: viewportSize), persist: false)
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(
        message: "Toggle linked Julia",
        data: ["active": state.isMandelbrotToJuliaActive ? "true" : "false"]
      )
    )
  }

  func setMandelbrotToJuliaActive(_ isActive: Bool) {
    apply(engine.setMandelbrotToJuliaActive(isActive, viewportSize: viewportSize), persist: false)
  }

  func setLinkedJuliaPoint(at point: Point2D, viewportSize: Size2D) {
    apply(engine.setLinkedJuliaPoint(at: point, viewportSize: viewportSize), persist: false)
  }

  func openLinkedJuliaFullScreen() {
    cancelZoomAnimation()
    apply(engine.openLinkedJuliaFullScreen())
  }

  func handleCanvasSingleTap(at point: Point2D, viewportSize: Size2D) {
    if state.isMandelbrotToJuliaActive && state.activeFractal == .mandelbrot {
      setLinkedJuliaPoint(at: point, viewportSize: viewportSize)
    } else {
      togglePureCanvas()
    }
  }
}
