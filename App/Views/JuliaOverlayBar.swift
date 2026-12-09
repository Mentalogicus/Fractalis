import FractalisCore
import SwiftUI

struct JuliaOverlayBar: View {
  let viewModel: ExplorerViewModel
  let usesSideBySideSliders: Bool

  private var realBinding: Binding<Double> {
    Binding(
      get: { viewModel.state.juliaReal },
      set: { viewModel.setJuliaReal($0, isEditing: true) }
    )
  }

  private var imagBinding: Binding<Double> {
    Binding(
      get: { viewModel.state.juliaImag },
      set: { viewModel.setJuliaImag($0, isEditing: true) }
    )
  }

  private var activePresetTitle: String {
    viewModel.state.matchingJuliaPreset?.name ?? "Custom"
  }

  var body: some View {
    VStack(spacing: usesSideBySideSliders ? DesignTokens.Spacing.xs : DesignTokens.Spacing.sm) {
      HStack(spacing: DesignTokens.Spacing.sm) {
        presetMenu
        Spacer(minLength: 0)
        if viewModel.pasteBadgeState != .hidden {
          StatusBadge(
            title: viewModel.pasteBadgeState == .pasted ? "Pasted" : "Invalid",
            isError: viewModel.pasteBadgeState == .invalid
          )
        }
        pasteButton
      }
      .animation(.easeInOut(duration: 0.15), value: viewModel.pasteBadgeState)

      slidersContent
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, usesSideBySideSliders ? DesignTokens.Spacing.sm : DesignTokens.Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: 24, style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.72))
    )
    .glassEffect(.regular, in: .rect(cornerRadius: 24))
  }

  private var presetMenu: some View {
    Menu {
      presetMenuItems
    } label: {
      presetPillLabel
    }
    #if os(iOS)
      .buttonStyle(.plain)
    #else
      .menuStyle(.borderlessButton)
    #endif
    .menuIndicator(.hidden)
    .fixedSize()
    .accessibilityLabel("Julia preset, \(activePresetTitle)")
  }

  @ViewBuilder
  private var presetMenuItems: some View {
    ForEach(JuliaPreset.curated) { preset in
      Button {
        viewModel.selectJuliaPreset(preset)
      } label: {
        if preset == viewModel.state.matchingJuliaPreset {
          Label(preset.name, systemImage: "checkmark")
        } else {
          Text(preset.name)
        }
      }
    }
  }

  private var pasteButton: some View {
    Button {
      viewModel.pasteJuliaConstant()
    } label: {
      Image(systemName: "doc.on.clipboard")
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .frame(width: 30, height: 30)
        .background(
          Circle()
            .fill(DesignTokens.Colors.surface.opacity(0.9))
        )
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Paste coordinates into c")
    .help("Paste coordinates into c")
  }

  private var presetPillLabel: some View {
    HStack(spacing: DesignTokens.Spacing.xs) {
      Image(systemName: "atom")
        .font(DesignTokens.Typography.caption)

      Text(activePresetTitle)
        .font(DesignTokens.Typography.caption.weight(.semibold))
        .lineLimit(1)
        .contentTransition(.identity)

      Image(systemName: "chevron.up.chevron.down")
        .font(.caption2.weight(.semibold))
    }
    .foregroundStyle(DesignTokens.Colors.primary)
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.xs + 2)
    .background(
      Capsule(style: .continuous)
        .fill(DesignTokens.Colors.primaryTint.opacity(0.65))
    )
    .fixedSize()
    .transaction { $0.animation = nil }
  }

  @ViewBuilder
  private var slidersContent: some View {
    if usesSideBySideSliders {
      HStack(spacing: DesignTokens.Spacing.md) {
        compactSliderRow(
          label: "cₓ",
          formattedValue: viewModel.formattedJuliaReal,
          value: realBinding,
          onEditingChanged: { editing in
            viewModel.setJuliaReal(viewModel.state.juliaReal, isEditing: editing)
          }
        )

        compactSliderRow(
          label: "cᵧ",
          formattedValue: viewModel.formattedJuliaImag,
          value: imagBinding,
          onEditingChanged: { editing in
            viewModel.setJuliaImag(viewModel.state.juliaImag, isEditing: editing)
          }
        )
      }
    } else {
      VStack(spacing: DesignTokens.Spacing.xs) {
        compactSliderRow(
          label: "cₓ",
          formattedValue: viewModel.formattedJuliaReal,
          value: realBinding,
          onEditingChanged: { editing in
            viewModel.setJuliaReal(viewModel.state.juliaReal, isEditing: editing)
          }
        )

        compactSliderRow(
          label: "cᵧ",
          formattedValue: viewModel.formattedJuliaImag,
          value: imagBinding,
          onEditingChanged: { editing in
            viewModel.setJuliaImag(viewModel.state.juliaImag, isEditing: editing)
          }
        )
      }
    }
  }

  private func compactSliderRow(
    label: String,
    formattedValue: String,
    value: Binding<Double>,
    onEditingChanged: @escaping (Bool) -> Void
  ) -> some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      Text(label)
        .font(DesignTokens.Typography.caption.weight(.semibold))
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .frame(width: 20, alignment: .leading)

      Slider(
        value: value,
        in: FractalMath.juliaParameterRange,
        step: 0.001,
        onEditingChanged: onEditingChanged
      )
      .tint(DesignTokens.Colors.primary)

      ZStack(alignment: .trailing) {
        Text("-0.000000")
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .lineLimit(1)
          .hidden()
          .accessibilityHidden(true)

        Text(formattedValue)
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .lineLimit(1)
          .foregroundStyle(DesignTokens.Colors.textPrimary)
      }
      .fixedSize()
    }
  }
}
