import FractalisCore
import SwiftUI

struct ControlsPanel: View {
  let viewModel: ExplorerViewModel
  let isCompactSheet: Bool

  var body: some View {
    VStack(spacing: 0) {
      if isCompactSheet {
        Capsule()
          .fill(DesignTokens.Colors.border)
          .frame(width: 36, height: 4)
          .padding(.top, DesignTokens.Spacing.sm)
      }

      header

      Divider()
        .overlay(DesignTokens.Colors.border)

      ScrollView {
        VStack(alignment: .leading, spacing: DesignTokens.Spacing.md) {
          IterationsControl(viewModel: viewModel)

          if viewModel.state.activeFractal == .julia {
            Divider()
              .overlay(DesignTokens.Colors.border)
            JuliaControls(viewModel: viewModel)
          }

          Divider()
            .overlay(DesignTokens.Colors.border)

          CoordinatesCard(viewModel: viewModel)
        }
        .padding(DesignTokens.Spacing.md)
      }
    }
    .fractalisGlassSurface(cornerRadius: DesignTokens.Radius.lg)
  }

  private var header: some View {
    HStack {
      Text("Controls")
        .font(DesignTokens.Typography.heading)
        .foregroundStyle(DesignTokens.Colors.textPrimary)

      Spacer()

      Button {
        viewModel.setControlsOpen(false)
      } label: {
        Image(systemName: "xmark")
          .font(DesignTokens.Typography.body.weight(.medium))
          .foregroundStyle(DesignTokens.Colors.textSecondary)
          .frame(
            width: DesignTokens.Ergonomics.minTouchTarget,
            height: DesignTokens.Ergonomics.minTouchTarget
          )
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Close Controls")
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, isCompactSheet ? DesignTokens.Spacing.sm : DesignTokens.Spacing.md)
  }
}

struct IterationsControl: View {
  let viewModel: ExplorerViewModel

  private var isAutoBinding: Binding<Bool> {
    Binding(
      get: { viewModel.state.iterationMode == .auto },
      set: { viewModel.setAutoIterations($0) }
    )
  }

  private var manualSliderBinding: Binding<Double> {
    Binding(
      get: { Double(viewModel.state.manualIterations) },
      set: { viewModel.setManualIterations(Int($0.rounded()), isEditing: true) }
    )
  }

  var body: some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
      HStack {
        Text("Max iterations")
          .font(DesignTokens.Typography.body)
          .foregroundStyle(DesignTokens.Colors.textPrimary)

        Spacer()

        Text("\(viewModel.state.activeIterations)")
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .foregroundStyle(DesignTokens.Colors.textPrimary)
          .padding(.horizontal, DesignTokens.Spacing.sm)
          .padding(.vertical, DesignTokens.Spacing.xs)
          .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
              .fill(DesignTokens.Colors.border.opacity(0.35))
          )
      }

      AutoIterationsToggle(isAuto: isAutoBinding)

      IterationsSlider(
        value: manualSliderBinding,
        displayValue: viewModel.state.manualIterations,
        isDisabled: viewModel.state.iterationMode == .auto,
        onEditingChanged: { editing in
          viewModel.setManualIterations(viewModel.state.manualIterations, isEditing: editing)
        }
      )
    }
  }
}

struct AutoIterationsToggle: View {
  @Binding var isAuto: Bool

  var body: some View {
    HStack {
      Text("Auto (scales with zoom)")
        .font(DesignTokens.Typography.caption)
        .foregroundStyle(DesignTokens.Colors.textSecondary)

      Spacer()

      Toggle("", isOn: $isAuto)
        .labelsHidden()
        .tint(DesignTokens.Colors.primary)
        .accessibilityLabel("Auto (scales with zoom)")
    }
  }
}

struct IterationsSlider: View {
  @Binding var value: Double
  let displayValue: Int
  let isDisabled: Bool
  let onEditingChanged: (Bool) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
      HStack {
        Text("Manual limit")
          .font(DesignTokens.Typography.caption)
          .foregroundStyle(DesignTokens.Colors.textSecondary)

        Spacer()

        Text("\(displayValue)")
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .foregroundStyle(DesignTokens.Colors.textSecondary)
      }

      Slider(
        value: $value,
        in: Double(
          FractalMath.manualIterationsRange.lowerBound)...Double(
            FractalMath.manualIterationsRange.upperBound
          ),
        step: Double(FractalMath.manualIterationsStep),
        onEditingChanged: onEditingChanged
      )
      .tint(DesignTokens.Colors.primary)
      .disabled(isDisabled)
    }
    .opacity(isDisabled ? 0.5 : 1.0)
  }
}

struct JuliaControls: View {
  let viewModel: ExplorerViewModel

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

  var body: some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
      HStack {
        Text("Julia constant (c)")
          .font(DesignTokens.Typography.body)
          .foregroundStyle(DesignTokens.Colors.textPrimary)

        Spacer()

        HStack(spacing: DesignTokens.Spacing.xs) {
          if viewModel.pasteBadgeState != .hidden {
            StatusPill(
              title: viewModel.pasteBadgeState == .pasted ? "Pasted" : "Invalid",
              isError: viewModel.pasteBadgeState == .invalid
            )
            .transition(.opacity.combined(with: .scale(scale: 0.92)))
          }

          PasteJuliaConstantButton {
            viewModel.pasteJuliaConstant()
          }
        }
      }
      .animation(.easeInOut(duration: 0.15), value: viewModel.pasteBadgeState)

      JuliaPresetPicker(
        activePreset: viewModel.state.matchingJuliaPreset,
        onSelect: { preset in
          viewModel.selectJuliaPreset(preset)
        }
      )

      ParameterSlider(
        title: "Real (cₓ)",
        formattedValue: viewModel.formattedJuliaReal,
        value: realBinding,
        range: FractalMath.juliaParameterRange,
        step: 0.001,
        onEditingChanged: { editing in
          viewModel.setJuliaReal(viewModel.state.juliaReal, isEditing: editing)
        }
      )

      ParameterSlider(
        title: "Imaginary (cᵧ)",
        formattedValue: viewModel.formattedJuliaImag,
        value: imagBinding,
        range: FractalMath.juliaParameterRange,
        step: 0.001,
        onEditingChanged: { editing in
          viewModel.setJuliaImag(viewModel.state.juliaImag, isEditing: editing)
        }
      )
    }
  }
}

struct PasteJuliaConstantButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "doc.on.clipboard")
        .font(DesignTokens.Typography.caption.weight(.medium))
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .frame(
          width: DesignTokens.Ergonomics.minTouchTarget,
          height: DesignTokens.Ergonomics.minTouchTarget
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("Paste coordinates into c")
    .accessibilityLabel("Paste coordinates into c")
  }
}

struct JuliaPresetPicker: View {
  let activePreset: JuliaPreset?
  let onSelect: (JuliaPreset) -> Void

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: DesignTokens.Spacing.sm) {
        ForEach(JuliaPreset.curated) { preset in
          let isActive = preset == activePreset
          Button {
            onSelect(preset)
          } label: {
            Text(preset.name)
              .font(DesignTokens.Typography.caption.weight(.medium))
              .foregroundStyle(
                isActive ? DesignTokens.Colors.primary : DesignTokens.Colors.textSecondary
              )
              .padding(.horizontal, DesignTokens.Spacing.md)
              .frame(minHeight: DesignTokens.Ergonomics.minTouchTarget)
              .background(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                  .fill(isActive ? DesignTokens.Colors.primaryTint : Color.clear)
              )
              .overlay(
                RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                  .strokeBorder(
                    isActive ? DesignTokens.Colors.primary : DesignTokens.Colors.border,
                    lineWidth: 1
                  )
              )
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.vertical, 2)
    }
  }
}

struct ParameterSlider: View {
  let title: LocalizedStringKey
  let formattedValue: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  let step: Double
  let onEditingChanged: (Bool) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
      HStack {
        Text(title)
          .font(DesignTokens.Typography.caption)
          .foregroundStyle(DesignTokens.Colors.textSecondary)

        Spacer()

        Text(formattedValue)
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .foregroundStyle(DesignTokens.Colors.textPrimary)
          .padding(.horizontal, DesignTokens.Spacing.sm)
          .padding(.vertical, DesignTokens.Spacing.xs)
          .background(
            RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
              .fill(DesignTokens.Colors.border.opacity(0.35))
          )
      }

      Slider(value: $value, in: range, step: step, onEditingChanged: onEditingChanged)
        .tint(DesignTokens.Colors.primary)
    }
  }
}

struct CoordinatesCard: View {
  let viewModel: ExplorerViewModel

  var body: some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.sm) {
      HStack {
        Text("Coordinates")
          .font(DesignTokens.Typography.caption)
          .foregroundStyle(DesignTokens.Colors.textSecondary)

        Spacer()

        HStack(spacing: DesignTokens.Spacing.xs) {
          if viewModel.isCopiedBadgeVisible {
            StatusPill(title: "Copied", systemImage: "checkmark", isError: false)
              .transition(.opacity.combined(with: .scale(scale: 0.92)))
          }

          CopyCoordinatesButton {
            viewModel.copyCoordinates()
          }
        }
      }
      .animation(.easeInOut(duration: 0.15), value: viewModel.isCopiedBadgeVisible)

      CenterReadout(
        centerReal: viewModel.formattedCenterReal,
        centerImag: viewModel.formattedCenterImag,
        zoom: viewModel.formattedZoom
      )

      if viewModel.state.activeFractal == .mandelbrot {
        ExploreJuliaHereButton {
          viewModel.exploreJuliaHere()
        }
        .padding(.top, DesignTokens.Spacing.xs)
      }
    }
    .padding(DesignTokens.Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.65))
    )
    .overlay(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
        .strokeBorder(DesignTokens.Colors.border, lineWidth: 1)
    )
  }
}

struct CenterReadout: View {
  let centerReal: String
  let centerImag: String
  let zoom: String

  var body: some View {
    VStack(spacing: DesignTokens.Spacing.xs) {
      row(label: "Re", value: centerReal)
      row(label: "Im", value: centerImag)
      row(label: "Zoom", value: zoom)
    }
  }

  private func row(label: LocalizedStringKey, value: String) -> some View {
    HStack {
      Text(label)
        .font(DesignTokens.Typography.caption)
        .foregroundStyle(DesignTokens.Colors.textSecondary)

      Spacer()

      Text(value)
        .font(DesignTokens.Typography.numeric)
        .monospacedDigit()
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .lineLimit(1)
        .truncationMode(.tail)
    }
  }
}

struct CopyCoordinatesButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "doc.on.doc")
        .font(DesignTokens.Typography.caption.weight(.medium))
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .frame(
          width: DesignTokens.Ergonomics.minTouchTarget,
          height: DesignTokens.Ergonomics.minTouchTarget
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("Copy coordinates")
    .accessibilityLabel("Copy coordinates")
  }
}

struct ExploreJuliaHereButton: View {
  let action: () -> Void

  var body: some View {
    PrimaryButton("Explore Julia here", systemImage: "sparkles", action: action)
  }
}

private struct StatusPill: View {
  let title: LocalizedStringKey
  let systemImage: String?
  let isError: Bool

  init(title: LocalizedStringKey, systemImage: String? = nil, isError: Bool) {
    self.title = title
    self.systemImage = systemImage
    self.isError = isError
  }

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.xs) {
      if let systemImage {
        Image(systemName: systemImage)
          .font(DesignTokens.Typography.caption.weight(.semibold))
      }
      Text(title)
        .font(DesignTokens.Typography.caption.weight(.medium))
    }
    .foregroundStyle(isError ? DesignTokens.Colors.onError : DesignTokens.Colors.onSuccess)
    .padding(.horizontal, DesignTokens.Spacing.sm)
    .padding(.vertical, 2)
    .background(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
        .fill(isError ? DesignTokens.Colors.error : DesignTokens.Colors.success)
    )
  }
}
