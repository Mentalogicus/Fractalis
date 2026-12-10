import FractalisCore
import SwiftUI

enum ChaosRuleColors {
  static func color(for index: Int) -> Color {
    switch index % 8 {
    case 0: Color(red: 0.22, green: 0.74, blue: 0.97)
    case 1: Color(red: 0.65, green: 0.55, blue: 0.98)
    case 2: Color(red: 0.29, green: 0.87, blue: 0.50)
    case 3: Color(red: 0.98, green: 0.75, blue: 0.14)
    case 4: Color(red: 0.96, green: 0.45, blue: 0.71)
    case 5: Color(red: 0.98, green: 0.57, blue: 0.24)
    case 6: Color(red: 0.18, green: 0.83, blue: 0.75)
    default: Color(red: 0.97, green: 0.44, blue: 0.44)
    }
  }

  static let shearHandleAccent = Color(red: 0.98, green: 0.75, blue: 0.14)
}

struct ChaosFrameLegendPill: View {
  let onDismiss: () -> Void

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      HStack(spacing: 4) {
        Circle()
          .fill(DesignTokens.Colors.primary)
          .frame(width: 7, height: 7)
        Text("Resize")
      }

      Text("·")
        .foregroundStyle(.tertiary)

      HStack(spacing: 4) {
        Rectangle()
          .fill(ChaosRuleColors.shearHandleAccent)
          .frame(width: 6, height: 6)
          .rotationEffect(.degrees(45))
        Text("Shear")
      }

      Text("·")
        .foregroundStyle(.tertiary)

      HStack(spacing: 4) {
        Circle()
          .stroke(DesignTokens.Colors.primary, lineWidth: 1.5)
          .frame(width: 7, height: 7)
        Text("Rotate")
      }

      Button(action: onDismiss) {
        Image(systemName: "xmark")
          .font(.caption2.weight(.bold))
          .foregroundStyle(.secondary)
          .frame(width: 22, height: 22)
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Hide handle legend")
    }
    .font(DesignTokens.Typography.caption)
    .foregroundStyle(DesignTokens.Colors.textSecondary)
    .padding(.leading, DesignTokens.Spacing.md)
    .padding(.trailing, DesignTokens.Spacing.xs)
    .padding(.vertical, DesignTokens.Spacing.xs + 2)
    .background(
      Capsule(style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.76))
    )
    .glassEffect(.regular, in: .capsule)
  }
}

/// Colour-matched floating probability slider for the currently selected Chaos copy frame.
struct ChaosSelectedProbabilityPill: View {
  let viewModel: ExplorerViewModel

  private var chaos: ChaosSettings { viewModel.state.chaos }
  private var selectedIndex: Int { chaos.selectedTransformIndex }
  private var accent: Color { ChaosRuleColors.color(for: selectedIndex) }

  private var normalizedPercent: Int {
    let probs = chaos.normalizedProbabilities
    let prob = probs.indices.contains(selectedIndex) ? probs[selectedIndex] : 0.0
    return Int((prob * 100.0).rounded())
  }

  private var weightBinding: Binding<Double> {
    Binding(
      get: { viewModel.state.chaos.selectedTransform.weight },
      set: { newWeight in
        var updated = viewModel.state.chaos.selectedTransform
        updated.weight = newWeight
        viewModel.updateChaosTransform(
          at: viewModel.state.chaos.selectedTransformIndex,
          transform: updated,
          isEditing: true
        )
      }
    )
  }

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm + 2) {
      HStack(spacing: 6) {
        Circle()
          .fill(accent)
          .frame(width: 8, height: 8)
        Text("f\(selectedIndex + 1)")
          .font(DesignTokens.Typography.numeric.weight(.bold))
          .monospacedDigit()
          .foregroundStyle(accent)
      }
      .fixedSize()

      Slider(
        value: weightBinding,
        in: AffineTransform2D.weightRange,
        step: 0.01,
        onEditingChanged: { editing in
          viewModel.updateChaosTransform(
            at: viewModel.state.chaos.selectedTransformIndex,
            transform: viewModel.state.chaos.selectedTransform,
            isEditing: editing
          )
        }
      )
      .tint(accent)

      ZStack(alignment: .trailing) {
        Text("100%")
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .hidden()
          .accessibilityHidden(true)

        Text("\(normalizedPercent)%")
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .foregroundStyle(DesignTokens.Colors.textPrimary)
      }
      .fixedSize()
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.xs + 2)
    .background(
      Capsule(style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.76))
    )
    .glassEffect(.regular, in: .capsule)
    .accessibilityElement(children: .combine)
    .accessibilityLabel("Rule f\(selectedIndex + 1) probability, \(normalizedPercent) percent")
  }
}

struct ChaosOverlayBar: View {
  let viewModel: ExplorerViewModel

  private var chaos: ChaosSettings { viewModel.state.chaos }
  private var activePresetTitle: String { chaos.activePreset.name }
  private var isEditingFrames: Bool { viewModel.state.isEditingChaosFrames }

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.xs + 2) {
      presetMenu

      iconPillButton(
        systemImage: "dice",
        label: "Randomize fractal",
        isHighlighted: false
      ) {
        viewModel.randomizeChaosFractal()
      }

      iconPillButton(
        systemImage: "pencil",
        label: isEditingFrames ? "Done editing frames" : "Edit copy frames",
        isHighlighted: isEditingFrames
      ) {
        viewModel.toggleEditingChaosFrames()
      }

      if isEditingFrames {
        frameEditButtons
      }
    }
    .padding(.horizontal, DesignTokens.Spacing.sm)
    .padding(.vertical, DesignTokens.Spacing.xs + 3)
    .background(
      Capsule(style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.76))
    )
    .glassEffect(.regular, in: .capsule)
    .animation(.easeInOut(duration: 0.18), value: isEditingFrames)
  }

  private var frameEditButtons: some View {
    HStack(spacing: DesignTokens.Spacing.xs + 2) {
      iconPillButton(
        systemImage: "plus",
        label: "Add copy frame",
        isHighlighted: false,
        isDisabled: !chaos.canAddTransform
      ) {
        viewModel.addChaosTransform()
      }

      iconPillButton(
        systemImage: "minus",
        label: "Remove copy frame",
        isHighlighted: false,
        isDisabled: !chaos.canRemoveTransform
      ) {
        viewModel.removeSelectedChaosTransform()
      }

      iconPillButton(
        systemImage: "questionmark",
        label: "Toggle handle legend",
        isHighlighted: viewModel.isChaosLegendVisible
      ) {
        viewModel.toggleChaosLegend()
      }
    }
    .transition(.opacity.combined(with: .scale(scale: 0.9)))
  }

  private func iconPillButton(
    systemImage: String,
    label: String,
    isHighlighted: Bool,
    isDisabled: Bool = false,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(
          isHighlighted
            ? DesignTokens.Colors.onPrimary
            : DesignTokens.Colors.textPrimary
        )
        .frame(width: 30, height: 30)
        .background(
          Circle()
            .fill(isHighlighted ? DesignTokens.Colors.primary : DesignTokens.Colors.surface.opacity(0.9))
        )
    }
    .buttonStyle(.plain)
    .disabled(isDisabled)
    .opacity(isDisabled ? 0.38 : 1.0)
    .accessibilityLabel(label)
    .help(label)
  }

  private var presetMenu: some View {
    Menu {
      ForEach(ChaosPreset.curated) { preset in
        Button {
          viewModel.selectChaosPreset(preset.id)
        } label: {
          if preset.id == chaos.presetID {
            Label(preset.name, systemImage: "checkmark")
          } else {
            Text(preset.name)
          }
        }
      }
    } label: {
      presetPillLabel
    }
    #if os(iOS)
      .buttonStyle(.plain)
    #else
      .menuStyle(.borderlessButton)
    #endif
    .menuIndicator(.hidden)
    .accessibilityLabel("Chaos preset, \(activePresetTitle)")
  }

  private var presetPillLabel: some View {
    HStack(spacing: DesignTokens.Spacing.xs) {
      Image(systemName: "leaf")
        .font(DesignTokens.Typography.caption)

      Text(activePresetTitle)
        .font(DesignTokens.Typography.caption.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.82)
        .contentTransition(.identity)

      Image(systemName: "chevron.up.chevron.down")
        .font(.caption2.weight(.semibold))
    }
    .foregroundStyle(DesignTokens.Colors.primary)
    .padding(.horizontal, DesignTokens.Spacing.sm + 2)
    .padding(.vertical, DesignTokens.Spacing.xs + 2)
    .background(
      Capsule(style: .continuous)
        .fill(DesignTokens.Colors.primaryTint.opacity(0.65))
    )
    .transaction { $0.animation = nil }
  }
}
