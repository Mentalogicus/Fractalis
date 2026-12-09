import Foundation

extension ExplorerEngine {
  /// Toggles live Mandelbrot-to-Julia linked exploration on or off (only valid while in Mandelbrot).
  @discardableResult
  public mutating func toggleMandelbrotToJulia(viewportSize: Size2D) -> ExplorerTransitionResult {
    setMandelbrotToJuliaActive(!state.isMandelbrotToJuliaActive, viewportSize: viewportSize)
  }

  /// Sets live Mandelbrot-to-Julia linked exploration on or off.
  /// When enabling, starts the reticle at the current Julia constant if already visible on screen,
  /// otherwise starts cleanly at the Mandelbrot viewport center.
  @discardableResult
  public mutating func setMandelbrotToJuliaActive(
    _ isActive: Bool,
    viewportSize: Size2D
  ) -> ExplorerTransitionResult {
    guard state.activeFractal == .mandelbrot else {
      state.isMandelbrotToJuliaActive = false
      return ExplorerTransitionResult(didChangePersistedState: false)
    }

    guard state.isMandelbrotToJuliaActive != isActive else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }

    state.isMandelbrotToJuliaActive = isActive
    if isActive {
      let existingJulia = ComplexBigPoint(real: state.juliaRealBig, imag: state.juliaImagBig)
      let checked = FractalMath.clampedLinkedPoint(
        existingJulia,
        viewportSize: viewportSize,
        viewport: state.mandelbrotView
      )
      if !checked.wasClamped && viewportSize.width > 56 && viewportSize.height > 56 {
        state.linkedJuliaRealBig = state.juliaRealBig
        state.linkedJuliaImagBig = state.juliaImagBig
      } else {
        state.linkedJuliaRealBig = state.mandelbrotView.centerRealBig
        state.linkedJuliaImagBig = state.mandelbrotView.centerImagBig
      }
      state.isPureCanvas = false
    }

    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  /// Updates the sampled Mandelbrot-to-Julia coordinate from a screen-space tap or reticle drag.
  @discardableResult
  public mutating func setLinkedJuliaPoint(
    at screenPoint: Point2D,
    viewportSize: Size2D
  ) -> ExplorerTransitionResult {
    guard state.isMandelbrotToJuliaActive, state.activeFractal == .mandelbrot else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    let complex = FractalMath.screenToComplexBigFloat(
      point: screenPoint,
      viewportSize: viewportSize,
      viewport: state.mandelbrotView
    )
    state.linkedJuliaRealBig = complex.real
    state.linkedJuliaImagBig = complex.imag
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  /// Gently clamps the linked crosshair inside the visible Mandelbrot canvas inset after pan/zoom/reset.
  /// Returns `true` only when the linked coordinate actually changed.
  @discardableResult
  public mutating func clampLinkedJuliaPointIfNeeded(viewportSize: Size2D, inset: Double = 28.0) -> Bool {
    guard state.isMandelbrotToJuliaActive, state.activeFractal == .mandelbrot else { return false }
    let current = ComplexBigPoint(real: state.linkedJuliaRealBig, imag: state.linkedJuliaImagBig)
    let result = FractalMath.clampedLinkedPoint(
      current,
      viewportSize: viewportSize,
      viewport: state.mandelbrotView,
      inset: inset
    )
    guard result.wasClamped else { return false }
    state.linkedJuliaRealBig = result.point.real
    state.linkedJuliaImagBig = result.point.imag
    return true
  }

  /// Promotes the current linked Mandelbrot point `c` into full-screen Julia exploration at full precision.
  @discardableResult
  public mutating func openLinkedJuliaFullScreen() -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let prevJulia = state.juliaView
    if prevJulia != .defaultJulia {
      var juliaHistory = state.juliaHistory
      juliaHistory.append(prevJulia)
      if juliaHistory.count > FractalMath.maxHistoryEntries {
        juliaHistory.removeFirst(juliaHistory.count - FractalMath.maxHistoryEntries)
      }
      state.juliaHistory = juliaHistory
    }

    state.juliaRealBig = state.linkedJuliaRealBig.clamped(to: FractalMath.juliaParameterRange)
    state.juliaImagBig = state.linkedJuliaImagBig.clamped(to: FractalMath.juliaParameterRange)
    state.juliaView = .defaultJulia
    state.isMandelbrotToJuliaActive = false
    state.activeFractal = .julia
    state.isControlsOpen = false
    return ExplorerTransitionResult(didChangePersistedState: true)
  }
}
