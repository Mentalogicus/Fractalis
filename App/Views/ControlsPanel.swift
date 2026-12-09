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
      } else {
        IterationsControl(viewModel: viewModel)
          .listRowBackground(DesignTokens.Colors.surface.opacity(0.92))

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

struct StatusBadge: View {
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
