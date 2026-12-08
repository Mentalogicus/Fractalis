import FractalisCore
import SwiftUI

struct ColourControls: View {
  let viewModel: ExplorerViewModel

  private var coloringModeBinding: Binding<ColoringMode> {
    Binding(
      get: { viewModel.state.palette.coloringMode },
      set: { viewModel.setColoringMode($0) }
    )
  }

  private var interiorStyleBinding: Binding<InteriorStyle> {
    Binding(
      get: { viewModel.state.palette.interiorStyle },
      set: { viewModel.setInteriorStyle($0) }
    )
  }

  private var cycleSpeedBinding: Binding<Double> {
    Binding(
      get: { viewModel.state.palette.cycleSpeed },
      set: { viewModel.setCycleSpeed($0, isEditing: true) }
    )
  }

  private var canReset: Bool {
    !viewModel.state.palette.isDefault || viewModel.state.isCyclingPalette
  }

  var body: some View {
    Section {
      VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
        Text("Colouring")
          .foregroundStyle(.secondary)
        Picker("Colouring", selection: coloringModeBinding) {
          ForEach(ColoringMode.allCases, id: \.self) { mode in
            Text(LocalizedStringKey(mode.displayName)).tag(mode)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
      }

      VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
        Text("Interior")
          .foregroundStyle(.secondary)
        Picker("Interior", selection: interiorStyleBinding) {
          ForEach(InteriorStyle.allCases, id: \.self) { style in
            Text(LocalizedStringKey(style.displayName)).tag(style)
          }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
      }

      VStack(alignment: .leading, spacing: DesignTokens.Spacing.xs) {
        HStack {
          Text("Cycle speed")
            .foregroundStyle(.secondary)
          Spacer()
          Text(viewModel.formattedCycleSpeed)
            .font(DesignTokens.Typography.numeric)
            .monospacedDigit()
            .foregroundStyle(.secondary)
          Button {
            viewModel.togglePaletteCycling()
          } label: {
            Label(
              viewModel.state.isCyclingPalette ? "Pause" : "Cycle",
              systemImage: viewModel.state.isCyclingPalette ? "pause.fill" : "play.fill"
            )
            .labelStyle(.iconOnly)
          }
          .buttonStyle(.bordered)
          .buttonBorderShape(.capsule)
          .controlSize(.small)
          .tint(DesignTokens.Colors.primary)
          .help(viewModel.state.isCyclingPalette ? "Pause colour cycling" : "Play colour cycling")
        }

        Slider(
          value: cycleSpeedBinding,
          in: PaletteSettings.cycleSpeedRange,
          step: 0.1,
          onEditingChanged: { editing in
            viewModel.setCycleSpeed(viewModel.state.palette.cycleSpeed, isEditing: editing)
          }
        )
        .tint(DesignTokens.Colors.primary)
      }
    } header: {
      HStack {
        Text("Colour")
        Spacer()
        Button {
          viewModel.resetPaletteSettings()
        } label: {
          Label("Reset colour settings", systemImage: "arrow.counterclockwise")
            .labelStyle(.iconOnly)
        }
        .buttonStyle(.borderless)
        .disabled(!canReset)
        .help("Reset colour settings")
      }
    }
  }
}
