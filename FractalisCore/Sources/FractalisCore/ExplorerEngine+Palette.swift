import Foundation

extension ExplorerEngine {
  @discardableResult
  public mutating func selectPalette(_ id: FractalPaletteID) -> ExplorerTransitionResult {
    guard state.palette.paletteID != id else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette.paletteID = id
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setPaletteOffset(_ value: Double) -> ExplorerTransitionResult {
    let wrapped = PaletteSettings.wrapOffset(value)
    let wasCycling = state.isCyclingPalette
    state.isCyclingPalette = false
    guard abs(state.palette.offset - wrapped) > 1e-9 || wasCycling else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette.offset = wrapped
    return ExplorerTransitionResult()
  }

  /// Advances `palette.offset` during live colour cycling without persisting on every frame.
  @discardableResult
  public mutating func advancePaletteCycle(deltaTime: Double) -> ExplorerTransitionResult {
    guard state.isCyclingPalette, deltaTime.isFinite, deltaTime > 0 else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    let clampedDelta = min(deltaTime, 0.1)
    let step = clampedDelta * PaletteSettings.baseCycleRate * state.palette.cycleSpeed
    state.palette.offset = PaletteSettings.wrapOffset(state.palette.offset + step)
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func setPaletteDensity(_ value: Double) -> ExplorerTransitionResult {
    let clamped = PaletteSettings.clampDensity(value)
    guard abs(state.palette.density - clamped) > 1e-9 else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette.density = clamped
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setColoringMode(_ mode: ColoringMode) -> ExplorerTransitionResult {
    guard state.palette.coloringMode != mode else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette.coloringMode = mode
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setInteriorStyle(_ style: InteriorStyle) -> ExplorerTransitionResult {
    guard state.palette.interiorStyle != style else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette.interiorStyle = style
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func setCycleSpeed(_ value: Double) -> ExplorerTransitionResult {
    let clamped = PaletteSettings.clampCycleSpeed(value)
    guard abs(state.palette.cycleSpeed - clamped) > 1e-9 else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette.cycleSpeed = clamped
    return ExplorerTransitionResult()
  }

  @discardableResult
  public mutating func togglePaletteCycling() -> ExplorerTransitionResult {
    setPaletteCycling(!state.isCyclingPalette)
  }

  @discardableResult
  public mutating func setPaletteCycling(_ isCycling: Bool) -> ExplorerTransitionResult {
    guard state.isCyclingPalette != isCycling else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.isCyclingPalette = isCycling
    // Persist the stopped offset when pausing cycling.
    return ExplorerTransitionResult(didChangePersistedState: !isCycling)
  }

  @discardableResult
  public mutating func togglePaletteBar(isCompactSheet: Bool = false) -> ExplorerTransitionResult {
    setPaletteBarOpen(!state.isPaletteBarOpen, isCompactSheet: isCompactSheet)
  }

  @discardableResult
  public mutating func setPaletteBarOpen(_ isOpen: Bool, isCompactSheet: Bool = false) -> ExplorerTransitionResult {
    guard state.isPaletteBarOpen != isOpen else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.isPaletteBarOpen = isOpen
    var didChangePersisted = false
    if isOpen && isCompactSheet && state.isControlsOpen {
      state.isControlsOpen = false
      didChangePersisted = true
    }
    return ExplorerTransitionResult(didChangePersistedState: didChangePersisted)
  }

  @discardableResult
  public mutating func resetPaletteSettings() -> ExplorerTransitionResult {
    guard !state.palette.isDefault || state.isCyclingPalette else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.palette = .default
    state.isCyclingPalette = false
    return ExplorerTransitionResult()
  }
}
