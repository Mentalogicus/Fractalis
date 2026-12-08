import Foundation

extension ExplorerEngine {
  @discardableResult
  public mutating func selectChaosPreset(_ id: ChaosPresetID) -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let preset = ChaosPreset.preset(for: id)
    state.chaos.presetID = id
    state.chaos.transforms = preset.transforms
    state.chaos.selectedTransformIndex = min(id == .barnsleyFern ? 1 : 0, preset.transforms.count - 1)
    if state.chaosView != .defaultChaos {
      pushChaosHistory(state.chaosView)
      state.chaosView = .defaultChaos
    }
    if id == .customSandbox {
      state.isEditingChaosFrames = true
    }
    state.isChaosPlaying = true
    state.chaosReplayToken &+= 1
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func resetChaosPreset() -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let preset = state.chaos.activePreset
    state.chaos.transforms = preset.transforms
    state.chaos.selectedTransformIndex = min(
      preset.id == .barnsleyFern ? 1 : 0,
      preset.transforms.count - 1
    )
    if state.chaosView != .defaultChaos {
      pushChaosHistory(state.chaosView)
      state.chaosView = .defaultChaos
    }
    state.isChaosPlaying = true
    state.chaosReplayToken &+= 1
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func randomizeChaosFractal(seed: UInt64? = nil) -> ExplorerTransitionResult {
    endGestureIfNeeded()
    let generated = ChaosPreset.generateRandom(seed: seed)
    state.chaos.presetID = .customSandbox
    state.chaos.transforms = generated
    state.chaos.selectedTransformIndex = 0
    if state.chaosView != .defaultChaos {
      pushChaosHistory(state.chaosView)
      state.chaosView = .defaultChaos
    }
    state.isChaosPlaying = true
    state.chaosReplayToken &+= 1
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func setChaosColoringMode(_ mode: ChaosColoringMode) -> ExplorerTransitionResult {
    guard state.chaos.coloringMode != mode else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.chaos.coloringMode = mode
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func setChaosPointBudget(_ budget: Int) -> ExplorerTransitionResult {
    let clamped = ChaosSettings.clampPointBudget(budget)
    guard state.chaos.pointBudget != clamped else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    let shrank = clamped < state.chaos.pointBudget
    state.chaos.pointBudget = clamped
    state.isChaosPlaying = true
    if shrank {
      state.chaosReplayToken &+= 1
    }
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func selectChaosTransform(at index: Int) -> ExplorerTransitionResult {
    guard state.chaos.transforms.indices.contains(index) else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    guard state.chaos.selectedTransformIndex != index else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.chaos.selectedTransformIndex = index
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func updateChaosTransform(
    at index: Int,
    transform: AffineTransform2D
  ) -> ExplorerTransitionResult {
    guard state.chaos.transforms.indices.contains(index) else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    guard state.chaos.transforms[index] != transform else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    state.chaos.transforms[index] = transform
    state.isChaosPlaying = true
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func addChaosTransform() -> ExplorerTransitionResult {
    guard state.chaos.transforms.count < ChaosSettings.maxTransforms else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    let preset = state.chaos.activePreset
    let nextIndex = state.chaos.transforms.count
    let angle = Double(nextIndex) * 1.1
    let offset = preset.refHalfSize * 0.42
    let targetX = preset.refCenterX + cos(angle) * offset
    let targetY = preset.refCenterY + sin(angle) * offset
    let scale = 0.45
    let shiftE = targetX - scale * preset.refCenterX
    let shiftF = targetY - scale * preset.refCenterY

    let rule = AffineTransform2D(
      id: "f\(nextIndex + 1)",
      name: "Copy \(nextIndex + 1)",
      a: scale,
      b: 0.0,
      c: 0.0,
      d: scale,
      e: shiftE,
      f: shiftF,
      weight: 0.25
    )
    state.chaos.transforms.append(rule)
    state.chaos.selectedTransformIndex = nextIndex
    state.isChaosPlaying = true
    state.chaosReplayToken &+= 1
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func removeSelectedChaosTransform() -> ExplorerTransitionResult {
    guard state.chaos.transforms.count > ChaosSettings.minTransforms else {
      return ExplorerTransitionResult(didChangePersistedState: false)
    }
    let idx = min(max(0, state.chaos.selectedTransformIndex), state.chaos.transforms.count - 1)
    state.chaos.transforms.remove(at: idx)
    // Renumber IDs cleanly f1..fn
    for pos in state.chaos.transforms.indices {
      state.chaos.transforms[pos].id = "f\(pos + 1)"
    }
    state.chaos.selectedTransformIndex = min(idx, state.chaos.transforms.count - 1)
    state.isChaosPlaying = true
    state.chaosReplayToken &+= 1
    return ExplorerTransitionResult(didChangePersistedState: true)
  }

  @discardableResult
  public mutating func toggleChaosPlaying() -> ExplorerTransitionResult {
    state.isChaosPlaying.toggle()
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func setChaosPlaying(_ playing: Bool) -> ExplorerTransitionResult {
    state.isChaosPlaying = playing
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func replayChaos() -> ExplorerTransitionResult {
    state.isChaosPlaying = true
    state.chaosReplayToken &+= 1
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  @discardableResult
  public mutating func toggleEditingChaosFrames() -> ExplorerTransitionResult {
    state.isEditingChaosFrames.toggle()
    if state.isEditingChaosFrames {
      state.isPureCanvas = false
    }
    return ExplorerTransitionResult(didChangePersistedState: false)
  }

  private mutating func pushChaosHistory(_ snapshot: ViewportState) {
    var history = state.chaosHistory
    history.append(snapshot)
    if history.count > FractalMath.maxHistoryEntries {
      history.removeFirst(history.count - FractalMath.maxHistoryEntries)
    }
    state.chaosHistory = history
  }
}
