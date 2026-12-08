import FractalisCore
import SwiftUI

struct ControlsPanel: View {
  let viewModel: ExplorerViewModel
  let showsCloseButton: Bool

  var body: some View {
    Group {
      if showsCloseButton {
        NavigationStack {
          controlsForm
            .navigationTitle("Controls")
            #if os(iOS)
              .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
              #if os(iOS)
                ToolbarItem(placement: .topBarTrailing) {
                  Button("Close Controls", systemImage: "xmark") {
                    viewModel.setControlsOpen(false)
                  }
                }
              #else
                ToolbarItem(placement: .cancellationAction) {
                  Button("Close Controls", systemImage: "xmark") {
                    viewModel.setControlsOpen(false)
                  }
                }
              #endif
            }
        }
      } else {
        controlsForm
          .navigationTitle("Controls")
      }
    }
    .tint(DesignTokens.Colors.primary)
  }

  private var controlsForm: some View {
    Form {
      if viewModel.state.activeFractal == .chaos {
        ChaosPresetSection(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))

        ChaosTransformSection(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))

        ColourControls(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))
      } else {
        IterationsControl(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))

        ColourControls(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))

        if viewModel.state.activeFractal == .julia {
          JuliaControls(viewModel: viewModel)
            .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))
        }

        CoordinatesCard(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))
      }

      DiagnosticsSection(viewModel: viewModel)
        .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))
    }
    .formStyle(.grouped)
    #if os(iOS)
      .listSectionSpacing(.compact)
    #endif
    .scrollContentBackground(.hidden)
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
      get: { log10(Double(max(FractalMath.manualIterationsRange.lowerBound, viewModel.state.manualIterations))) },
      set: {
        let linear = Int(pow(10.0, $0).rounded())
        viewModel.setManualIterations(linear, isEditing: true)
      }
    )
  }

  var body: some View {
    Section {
      AutoIterationsToggle(
        isAuto: isAutoBinding,
        activeIterations: viewModel.state.activeIterations
      )

      IterationsSlider(
        value: manualSliderBinding,
        displayValue: viewModel.state.manualIterations,
        isDisabled: viewModel.state.iterationMode == .auto,
        onEditingChanged: { editing in
          viewModel.setManualIterations(viewModel.state.manualIterations, isEditing: editing)
        }
      )
    } header: {
      Text("Max iterations")
    }
  }
}

struct AutoIterationsToggle: View {
  @Binding var isAuto: Bool
  let activeIterations: Int

  var body: some View {
    Toggle(isOn: $isAuto) {
      HStack {
        Text("Auto (scales with zoom)")
        Spacer()
        Text(FractalMath.formatGroupedInteger(activeIterations))
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .foregroundStyle(.secondary)
      }
    }
    .tint(DesignTokens.Colors.primary)
  }
}

struct IterationsSlider: View {
  @Binding var value: Double
  let displayValue: Int
  let isDisabled: Bool
  let onEditingChanged: (Bool) -> Void

  private static let logRange: ClosedRange<Double> =
    log10(
      Double(FractalMath.manualIterationsRange.lowerBound))...log10(
      Double(FractalMath.manualIterationsRange.upperBound)
    )

  var body: some View {
    VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
      LabeledContent("Manual limit") {
        Text(FractalMath.formatGroupedInteger(displayValue))
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
      }
      .foregroundStyle(isDisabled ? .tertiary : .secondary)

      Slider(
        value: $value,
        in: Self.logRange,
        onEditingChanged: onEditingChanged
      )
      .tint(DesignTokens.Colors.primary)
      .disabled(isDisabled)
    }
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
    Section {
      JuliaPresetPicker(
        activePreset: viewModel.state.matchingJuliaPreset,
        onSelect: { preset in
          viewModel.selectJuliaPreset(preset)
        }
      )
      .listRowInsets(EdgeInsets(top: DesignTokens.Spacing.sm, leading: 0, bottom: DesignTokens.Spacing.sm, trailing: 0))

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
    } header: {
      HStack {
        Text("Julia constant (c)")
        Spacer()
        if viewModel.pasteBadgeState != .hidden {
          StatusBadge(
            title: viewModel.pasteBadgeState == .pasted ? "Pasted" : "Invalid",
            isError: viewModel.pasteBadgeState == .invalid
          )
        }
        PasteJuliaConstantButton {
          viewModel.pasteJuliaConstant()
        }
      }
      .animation(.easeInOut(duration: 0.15), value: viewModel.pasteBadgeState)
    }
  }
}

struct PasteJuliaConstantButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Paste coordinates into c", systemImage: "doc.on.clipboard")
        .labelStyle(.iconOnly)
    }
    .buttonStyle(.borderless)
    .help("Paste coordinates into c")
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
          Button(preset.name) {
            onSelect(preset)
          }
          .buttonStyle(.bordered)
          .buttonBorderShape(.capsule)
          .controlSize(.small)
          .tint(isActive ? DesignTokens.Colors.primary : .secondary)
          .fontWeight(isActive ? .semibold : .regular)
        }
      }
      .padding(.horizontal, DesignTokens.Spacing.md)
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
      LabeledContent(title) {
        Text(formattedValue)
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
      }

      Slider(value: $value, in: range, step: step, onEditingChanged: onEditingChanged)
        .tint(DesignTokens.Colors.primary)
    }
  }
}

struct CoordinatesCard: View {
  let viewModel: ExplorerViewModel

  var body: some View {
    Section {
      CenterReadout(
        centerReal: viewModel.formattedCenterReal,
        centerImag: viewModel.formattedCenterImag,
        zoom: viewModel.formattedZoom
      )

      if viewModel.state.activeFractal == .mandelbrot {
        ExploreJuliaHereButton {
          viewModel.exploreJuliaHere()
        }
        .listRowInsets(
          EdgeInsets(
            top: DesignTokens.Spacing.sm,
            leading: DesignTokens.Spacing.md,
            bottom: DesignTokens.Spacing.sm,
            trailing: DesignTokens.Spacing.md
          )
        )
      }
    } header: {
      HStack(spacing: DesignTokens.Spacing.sm) {
        Text("Coordinates")
        Spacer()
        switch viewModel.coordinatesBadgeState {
        case .hidden:
          EmptyView()
        case .copied:
          StatusBadge(title: "Copied", systemImage: "checkmark", isError: false)
        case .pasted:
          StatusBadge(title: "Pasted", systemImage: "checkmark", isError: false)
        case .invalid:
          StatusBadge(title: "Invalid", isError: true)
        }
        PasteCoordinatesButton {
          viewModel.pasteViewportCoordinates()
        }
        CopyCoordinatesButton {
          viewModel.copyCoordinates()
        }
      }
      .animation(.easeInOut(duration: 0.15), value: viewModel.coordinatesBadgeState)
    }
  }
}

struct CenterReadout: View {
  let centerReal: String
  let centerImag: String
  let zoom: String

  var body: some View {
    Group {
      LabeledContent("Re") {
        Text(centerReal)
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      LabeledContent("Im") {
        Text(centerImag)
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      LabeledContent("Zoom") {
        Text(zoom)
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .lineLimit(1)
      }
    }
  }
}

struct PasteCoordinatesButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Paste coordinates", systemImage: "doc.on.clipboard")
        .labelStyle(.iconOnly)
    }
    .buttonStyle(.borderless)
    .help("Paste coordinates")
  }
}

struct CopyCoordinatesButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Copy coordinates", systemImage: "doc.on.doc")
        .labelStyle(.iconOnly)
    }
    .buttonStyle(.borderless)
    .help("Copy coordinates")
  }
}

struct ExploreJuliaHereButton: View {
  let action: () -> Void

  var body: some View {
    PrimaryButton("Explore Julia here", systemImage: "sparkles", action: action)
  }
}

private struct StatusBadge: View {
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
          .font(.caption2.weight(.bold))
      }
      Text(title)
        .font(.caption2.weight(.semibold))
    }
    .foregroundStyle(isError ? DesignTokens.Colors.onError : DesignTokens.Colors.onSuccess)
    .padding(.horizontal, DesignTokens.Spacing.sm)
    .padding(.vertical, 2)
    .background(
      Capsule(style: .continuous)
        .fill(isError ? DesignTokens.Colors.error : DesignTokens.Colors.success)
    )
  }
}
