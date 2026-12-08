import Foundation
import FractalisCore

extension ExplorerViewModel {
  var formattedChaosPoints: String {
    let budget = state.chaos.pointBudget
    let plotted = min(budget, max(0, renderedChaosPoints))
    if plotted >= budget || !state.isChaosPlaying && plotted == 0 {
      return ChaosSettings.formatPointCount(budget)
    }
    return "\(ChaosSettings.formatPointCount(plotted)) / \(ChaosSettings.formatPointCount(budget))"
  }

  func setRenderedChaosPoints(_ count: Int) {
    renderedChaosPoints = count
  }

  func selectChaosPreset(_ id: ChaosPresetID) {
    cancelZoomAnimation()
    clearChaosHighlight()
    renderedChaosPoints = 0
    apply(engine.selectChaosPreset(id))
    recordDiagnosticBreadcrumb(CrashBreadcrumb(message: "Select Chaos preset", data: ["id": id.rawValue]))
  }

  func resetChaosPreset() {
    cancelZoomAnimation()
    clearChaosHighlight()
    renderedChaosPoints = 0
    apply(engine.resetChaosPreset())
    recordDiagnosticBreadcrumb(CrashBreadcrumb(message: "Reset Chaos preset"))
  }

  func randomizeChaosFractal() {
    cancelZoomAnimation()
    clearChaosHighlight()
    renderedChaosPoints = 0
    apply(engine.randomizeChaosFractal())
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(message: "Randomize Chaos", data: ["rules": "\(state.chaos.transforms.count)"])
    )
  }

  func setChaosColoringMode(_ mode: ChaosColoringMode) {
    apply(engine.setChaosColoringMode(mode))
  }

  func setChaosPointBudget(_ budget: Int, isEditing: Bool) {
    isInteracting = isEditing
    apply(engine.setChaosPointBudget(budget), persist: !isEditing)
  }

  func selectChaosTransform(at index: Int, pulseHighlight: Bool) {
    apply(engine.selectChaosTransform(at: index))
    if pulseHighlight {
      pulseChaosHighlight(for: index)
    }
  }

  func updateChaosTransform(at index: Int, transform: AffineTransform2D, isEditing: Bool) {
    isInteracting = isEditing
    apply(engine.updateChaosTransform(at: index, transform: transform), persist: !isEditing)
  }

  func addChaosTransform() {
    apply(engine.addChaosTransform())
    pulseChaosHighlight(for: state.chaos.selectedTransformIndex)
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(message: "Add Chaos rule", data: ["rules": "\(state.chaos.transforms.count)"])
    )
  }

  func removeSelectedChaosTransform() {
    clearChaosHighlight()
    apply(engine.removeSelectedChaosTransform())
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(message: "Remove Chaos rule", data: ["rules": "\(state.chaos.transforms.count)"])
    )
  }

  func toggleChaosPlaying() {
    apply(engine.toggleChaosPlaying(), persist: false)
  }

  func replayChaos() {
    renderedChaosPoints = 0
    apply(engine.replayChaos(), persist: false)
  }

  func toggleEditingChaosFrames() {
    apply(engine.toggleEditingChaosFrames(), persist: false)
    recordDiagnosticBreadcrumb(
      CrashBreadcrumb(
        message: "Toggle Edit Frames",
        data: ["active": state.isEditingChaosFrames ? "true" : "false"]
      )
    )
  }

  func toggleChaosLegend() {
    isChaosLegendVisible.toggle()
  }

  private func pulseChaosHighlight(for index: Int) {
    chaosHighlightTask?.cancel()
    highlightedChaosTransformIndex = index
    chaosHighlightTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(1300))
      guard !Task.isCancelled else { return }
      self?.highlightedChaosTransformIndex = nil
    }
  }

  private func clearChaosHighlight() {
    chaosHighlightTask?.cancel()
    chaosHighlightTask = nil
    highlightedChaosTransformIndex = nil
  }
}
