import Foundation

public struct ExplorerTransitionResult: Equatable, Sendable {
  public var hitMaxZoomLimit: Bool
  public var didChangePersistedState: Bool

  public init(hitMaxZoomLimit: Bool = false, didChangePersistedState: Bool = true) {
    self.hitMaxZoomLimit = hitMaxZoomLimit
    self.didChangePersistedState = didChangePersistedState
  }
}

/// Pure-Swift state engine for Interactive Fractal Explorer actions, history snapshots,
/// independent Mandelbrot/Julia view restoration, and coordinate transfers.
public struct ExplorerEngine: Sendable {
  public internal(set) var state: ExplorerState
  private var gestureStartViewport: ViewportState?
  private var gestureDidMutate = false

  public init(state: ExplorerState = .default) {
    self.state = state
  }

  @discardableResult
  public mutating func switchFractal(to kind: FractalKind) -> ExplorerTransitionResult {
    guard state.activeFractal != kind else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    endGestureIfNeeded()
    state.activeFractal = kind
    if kind != .mandelbrot {
      state.isMandelbrotToJuliaActive = false
    }
    return ExplorerTransitionResult()
  }

  public mutating func beginGesture() {
    if gestureStartViewport == nil {
      gestureStartViewport = state.activeViewport
      gestureDidMutate = false
    }
  }

  @discardableResult
  public mutating func pan(deltaX: Double, deltaY: Double, viewportSize: Size2D) -> ExplorerTransitionResult {
    if gestureStartViewport == nil {
      gestureStartViewport = state.activeViewport
    }
    guard let origin = gestureStartViewport else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    let updated = FractalMath.pannedViewport(
      from: origin,
      deltaX: deltaX,
      deltaY: deltaY,
      viewportSize: viewportSize
    )
    if updated != state.activeViewport {
      state.activeViewport = updated
      gestureDidMutate = true
      clampLinkedJuliaPointIfNeeded(viewportSize: viewportSize)
    }
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func incrementalPan(
    deltaX: Double,
    deltaY: Double,
    viewportSize: Size2D
  ) -> ExplorerTransitionResult {
    if gestureStartViewport == nil {
      gestureStartViewport = state.activeViewport
    }
    let updated = FractalMath.pannedViewport(
      from: state.activeViewport,
      deltaX: deltaX,
      deltaY: deltaY,
      viewportSize: viewportSize
    )
    if updated != state.activeViewport {
      state.activeViewport = updated
      gestureDidMutate = true
      clampLinkedJuliaPointIfNeeded(viewportSize: viewportSize)
    }
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func zoom(
    factor: Double,
    anchor: Point2D,
    viewportSize: Size2D,
    pushHistoryImmediately: Bool = false
  ) -> ExplorerTransitionResult {
    let previous = state.activeViewport
    if !pushHistoryImmediately && gestureStartViewport == nil {
      gestureStartViewport = previous
    }

    var result = FractalMath.zoomedViewport(
      from: previous,
      factor: factor,
      anchor: anchor,
      viewportSize: viewportSize
    )
    if state.activeFractal == .chaos {
      let maxChaosLog10 = log10(ChaosSettings.maxZoom)
      if result.viewport.log10Zoom > maxChaosLog10 {
        let clampedFactor = pow(10.0, maxChaosLog10 - previous.log10Zoom)
        result = FractalMath.zoomedViewport(
          from: previous,
          factor: clampedFactor,
          anchor: anchor,
          viewportSize: viewportSize
        )
      }
    }

    if result.viewport != previous {
      if pushHistoryImmediately {
        pushHistory(previous)
      } else {
        gestureDidMutate = true
      }
      state.activeViewport = result.viewport
      clampLinkedJuliaPointIfNeeded(viewportSize: viewportSize)
      return ExplorerTransitionResult(
        hitMaxZoomLimit: result.hitMaxZoomLimit,
        didChangePersistedState: pushHistoryImmediately
      )
    }

    return ExplorerTransitionResult(
      hitMaxZoomLimit: result.hitMaxZoomLimit,
      didChangePersistedState: false
    )
  }

  @discardableResult
  public mutating func endGesture() -> ExplorerTransitionResult {
    endGestureIfNeeded()
  }

  @discardableResult
  mutating func endGestureIfNeeded() -> ExplorerTransitionResult {
    defer {
      gestureStartViewport = nil
      gestureDidMutate = false
    }
    guard let start = gestureStartViewport, gestureDidMutate, start != state.activeViewport else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    pushHistory(start)
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func doubleTapZoom(at anchor: Point2D, viewportSize: Size2D) -> ExplorerTransitionResult {
    endGestureIfNeeded()
    return zoom(factor: 2.0, anchor: anchor, viewportSize: viewportSize, pushHistoryImmediately: true)
  }

  @discardableResult
  public mutating func keyboardZoom(zoomIn: Bool, viewportSize: Size2D) -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let center = Point2D(x: viewportSize.width * 0.5, y: viewportSize.height * 0.5)
    let factor = zoomIn ? 1.5 : (1.0 / 1.5)
    return zoom(factor: factor, anchor: center, viewportSize: viewportSize, pushHistoryImmediately: true)
  }

  @discardableResult
  public mutating func stepBack() -> ExplorerTransitionResult {
    endGestureIfNeeded()
    var history = state.activeHistory
    guard let previous = history.popLast() else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.activeHistory = history
    state.activeViewport = previous
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func resetView() -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let target = ViewportState.defaultViewport(for: state.activeFractal)
    let current = state.activeViewport
    guard current != target else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    pushHistory(current)
    state.activeViewport = target
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setIterationMode(_ mode: IterationMode) -> ExplorerTransitionResult {
    guard state.iterationMode != mode else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.iterationMode = mode
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setManualIterations(_ value: Int) -> ExplorerTransitionResult {
    let clamped = FractalMath.clampManualIterations(value)
    guard state.manualIterations != clamped else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.manualIterations = clamped
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func selectJuliaPreset(_ preset: JuliaPreset) -> ExplorerTransitionResult {
    state.juliaReal = FractalMath.clampJuliaParameter(preset.real)
    state.juliaImag = FractalMath.clampJuliaParameter(preset.imag)
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setJuliaReal(_ value: Double) -> ExplorerTransitionResult {
    let clamped = FractalMath.clampJuliaParameter(value)
    guard state.juliaReal != clamped else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.juliaReal = clamped
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setJuliaImag(_ value: Double) -> ExplorerTransitionResult {
    let clamped = FractalMath.clampJuliaParameter(value)
    guard state.juliaImag != clamped else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.juliaImag = clamped
    return ExplorerTransitionResult()
  }

  /// Transfers Mandelbrot's current center into Julia's constant `c` at full precision,
  /// saves Julia's previous non-default view to Julia's history, resets Julia to `1.0x`,
  /// switches to Julia, and closes Controls for a full-screen reveal.
  @discardableResult
  public mutating func exploreJuliaHere() -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let mandel = state.mandelbrotView
    let prevJulia = state.juliaView
    if prevJulia != .defaultJulia {
      var juliaHistory = state.juliaHistory
      juliaHistory.append(prevJulia)
      if juliaHistory.count > FractalMath.maxHistoryEntries {
        juliaHistory.removeFirst(juliaHistory.count - FractalMath.maxHistoryEntries)
      }
      state.juliaHistory = juliaHistory
    }

    state.juliaRealBig = mandel.centerRealBig.clamped(to: FractalMath.juliaParameterRange)
    state.juliaImagBig = mandel.centerImagBig.clamped(to: FractalMath.juliaParameterRange)
    state.juliaView = .defaultJulia
    state.activeFractal = .julia
    state.isControlsOpen = false
    return ExplorerTransitionResult()
  }

  /// Parses clipboard text and updates `juliaRealBig` / `juliaImagBig` at full arbitrary precision if valid.
  @discardableResult
  public mutating func pasteJuliaConstant(from text: String) -> Bool {
    guard let parsed = FractalMath.parseDeepCoordinates(text, coordinateRange: FractalMath.juliaParameterRange) else {
      return false
    }
    state.juliaRealBig = parsed.real
    state.juliaImagBig = parsed.imag
    return true
  }

  /// Parses clipboard text (including optional `Zoom:`) and jumps the active viewport to that location
  /// at full arbitrary precision, pushing the previous viewport onto `activeHistory`.
  @discardableResult
  public mutating func pasteViewportCoordinates(from text: String) -> Bool {
    guard let parsed = FractalMath.parseDeepCoordinates(text, coordinateRange: FractalMath.coordinateRange) else {
      return false
    }
    endGestureIfNeeded()
    let previous = state.activeViewport
    let targetLog10 = parsed.log10Zoom ?? previous.log10Zoom
    let target = ViewportState(
      centerRealBig: parsed.real,
      centerImagBig: parsed.imag,
      log10Zoom: targetLog10
    )
    if target != previous {
      pushHistory(previous)
      state.activeViewport = target
    }
    return true
  }

  public func clipboardCoordinatesString() -> String {
    FractalMath.formatClipboardString(viewport: state.activeViewport)
  }

  @discardableResult
  public mutating func toggleControls(isCompactSheet: Bool = false) -> ExplorerTransitionResult {
    setControlsOpen(!state.isControlsOpen, isCompactSheet: isCompactSheet)
  }

  @discardableResult
  public mutating func setControlsOpen(_ isOpen: Bool, isCompactSheet: Bool = false) -> ExplorerTransitionResult {
    guard state.isControlsOpen != isOpen else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.isControlsOpen = isOpen
    if isOpen && isCompactSheet {
      state.isPaletteBarOpen = false
    }
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func togglePureCanvas() -> ExplorerTransitionResult {
    state.isPureCanvas.toggle()
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func setCrashReportingEnabled(_ enabled: Bool) -> ExplorerTransitionResult {
    guard state.isCrashReportingEnabled != enabled else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.isCrashReportingEnabled = enabled
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  private mutating func pushHistory(_ snapshot: ViewportState) {
    var history = state.activeHistory
    history.append(snapshot)
    if history.count > FractalMath.maxHistoryEntries {
      history.removeFirst(history.count - FractalMath.maxHistoryEntries)
    }
    state.activeHistory = history
  }
}
