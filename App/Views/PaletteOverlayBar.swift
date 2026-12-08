import FractalisCore
import SwiftUI

extension FractalisCore.RGBColor {
  var swiftUIColor: Color {
    Color(red: r, green: g, blue: b)
  }
}

extension FractalPalette {
  var previewGradient: LinearGradient {
    LinearGradient(
      colors: stops.map(\.swiftUIColor),
      startPoint: .topLeading,
      endPoint: .bottomTrailing
    )
  }
}

struct PaletteToggleButton: View {
  let isOpen: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "paintpalette")
        .symbolVariant(isOpen ? .fill : .none)
        .font(.body.weight(.medium))
        .foregroundStyle(isOpen ? DesignTokens.Colors.primary : DesignTokens.Colors.textPrimary)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .glassEffect(.regular, in: .circle)
    .accessibilityLabel(isOpen ? "Close Colour Palettes" : "Open Colour Palettes")
    .help("Colour Palettes")
  }
}

struct PaletteOverlayBar: View {
  let viewModel: ExplorerViewModel
  let usesSideBySideSliders: Bool
  let onClose: () -> Void

  private var densityLogBinding: Binding<Double> {
    Binding(
      get: { log2(viewModel.state.palette.density) },
      set: { viewModel.setPaletteDensity(pow(2.0, $0), isEditing: true) }
    )
  }

  var body: some View {
    VStack(spacing: usesSideBySideSliders ? DesignTokens.Spacing.xs + 2 : DesignTokens.Spacing.sm) {
      headerRow
      swatchRow
      slidersContent
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, usesSideBySideSliders ? DesignTokens.Spacing.sm : DesignTokens.Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: 24, style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.76))
    )
    .glassEffect(.regular, in: .rect(cornerRadius: 24))
  }

  private var headerRow: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      Text(viewModel.activePalette.name)
        .font(DesignTokens.Typography.caption.weight(.semibold))
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .lineLimit(1)
        .contentTransition(.identity)

      Spacer(minLength: 0)

      cycleButton

      Button(action: onClose) {
        Image(systemName: "xmark")
          .font(.caption.weight(.semibold))
          .foregroundStyle(DesignTokens.Colors.textSecondary)
          .frame(width: 28, height: 28)
          .background(
            Circle()
              .fill(DesignTokens.Colors.surface.opacity(0.65))
          )
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Close Colour Palettes")
    }
  }

  private var cycleButton: some View {
    let isCycling = viewModel.state.isCyclingPalette
    return Button {
      viewModel.togglePaletteCycling()
    } label: {
      HStack(spacing: DesignTokens.Spacing.xs) {
        Image(systemName: isCycling ? "pause.fill" : "play.fill")
          .font(.caption2.weight(.semibold))
        ZStack {
          Text("Pause")
            .font(DesignTokens.Typography.caption.weight(.semibold))
            .hidden()
            .accessibilityHidden(true)
          Text(isCycling ? "Pause" : "Cycle")
            .font(DesignTokens.Typography.caption.weight(.semibold))
            .contentTransition(.identity)
        }
      }
      .foregroundStyle(isCycling ? DesignTokens.Colors.onPrimary : DesignTokens.Colors.primary)
      .padding(.horizontal, DesignTokens.Spacing.sm + 2)
      .padding(.vertical, DesignTokens.Spacing.xs + 1)
      .background(
        Capsule(style: .continuous)
          .fill(isCycling ? DesignTokens.Colors.primary : DesignTokens.Colors.primaryTint.opacity(0.65))
      )
      .fixedSize()
      .transaction { $0.animation = nil }
    }
    .buttonStyle(.plain)
    .accessibilityLabel(isCycling ? "Pause colour cycling" : "Play colour cycling")
  }

  private var swatchRow: some View {
    HStack(spacing: 0) {
      ForEach(FractalPalette.all) { palette in
        let isSelected = palette.id == viewModel.state.palette.paletteID
        Button {
          viewModel.selectPalette(palette.id)
        } label: {
          Circle()
            .fill(palette.previewGradient)
            .frame(width: 28, height: 28)
            .overlay(
              Circle()
                .strokeBorder(
                  isSelected ? Color.white : Color.white.opacity(0.18),
                  lineWidth: isSelected ? 2 : 1
                )
            )
            .overlay(
              Circle()
                .stroke(DesignTokens.Colors.primary, lineWidth: isSelected ? 2 : 0)
                .padding(-3)
            )
            .scaleEffect(isSelected ? 1.08 : 1.0)
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(palette.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .help(palette.name)
      }
    }
    .animation(.easeInOut(duration: 0.15), value: viewModel.state.palette.paletteID)
  }

  @ViewBuilder
  private var slidersContent: some View {
    let offsetSlider = PaletteOffsetSliderRow(viewModel: viewModel)

    let densitySlider = PaletteSliderRow(
      label: "Density",
      formattedValue: viewModel.formattedPaletteDensity,
      sizingTemplate: "0.25×",
      value: densityLogBinding,
      range: PaletteSettings.densityLogRange,
      onEditingChanged: { editing in
        viewModel.setPaletteDensity(viewModel.state.palette.density, isEditing: editing)
      }
    )

    if usesSideBySideSliders {
      HStack(spacing: DesignTokens.Spacing.md) {
        offsetSlider
        densitySlider
      }
    } else {
      VStack(spacing: DesignTokens.Spacing.xs) {
        offsetSlider
        densitySlider
      }
    }
  }
}

/// Isolated subview so only the Offset slider tracks `livePaletteOffset` during 60–120fps colour cycling.
private struct PaletteOffsetSliderRow: View {
  let viewModel: ExplorerViewModel

  private var offsetBinding: Binding<Double> {
    Binding(
      get: { viewModel.livePaletteOffset },
      set: { viewModel.setPaletteOffset($0, isEditing: true) }
    )
  }

  var body: some View {
    PaletteSliderRow(
      label: "Offset",
      formattedValue: viewModel.formattedPaletteOffset,
      sizingTemplate: "100%",
      value: offsetBinding,
      range: 0.0...1.0,
      onEditingChanged: { editing in
        viewModel.setPaletteOffset(viewModel.livePaletteOffset, isEditing: editing)
      }
    )
  }
}

private struct PaletteSliderRow: View {
  let label: String
  let formattedValue: String
  let sizingTemplate: String
  @Binding var value: Double
  let range: ClosedRange<Double>
  let onEditingChanged: (Bool) -> Void

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      ZStack(alignment: .leading) {
        Text("Density")
          .font(DesignTokens.Typography.caption.weight(.semibold))
          .lineLimit(1)
          .hidden()
          .accessibilityHidden(true)

        Text(label)
          .font(DesignTokens.Typography.caption.weight(.semibold))
          .lineLimit(1)
          .foregroundStyle(DesignTokens.Colors.textSecondary)
      }
      .fixedSize()

      Slider(
        value: $value,
        in: range,
        onEditingChanged: onEditingChanged
      )
      .tint(DesignTokens.Colors.primary)

      ZStack(alignment: .trailing) {
        Text(sizingTemplate)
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
