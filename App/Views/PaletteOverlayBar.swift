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

  @State private var isSpeedPopoverPresented = false

  private var densityLogBinding: Binding<Double> {
    Binding(
      get: { log2(viewModel.state.palette.density) },
      set: { viewModel.setPaletteDensity(pow(2.0, $0), isEditing: true) }
    )
  }

  private var showsColoringModeToggle: Bool {
    viewModel.state.activeFractal != .chaos || viewModel.state.chaos.coloringMode == .density
  }

  private var canResetPalette: Bool {
    !viewModel.state.palette.isDefault || viewModel.state.isCyclingPalette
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
      if showsColoringModeToggle {
        coloringModeControl
      }

      Spacer(minLength: 0)

      if canResetPalette {
        Button("Reset") {
          viewModel.resetPaletteSettings()
        }
        .font(DesignTokens.Typography.caption.weight(.semibold))
        .foregroundStyle(DesignTokens.Colors.textSecondary)
        .buttonStyle(.plain)
        .padding(.horizontal, DesignTokens.Spacing.xs)
        .accessibilityLabel("Reset colour settings")
        .help("Reset colour settings")
      }

      cycleSpeedButton
      cycleButton
    }
  }

  private var coloringModeControl: some View {
    HStack(spacing: 2) {
      ForEach(ColoringMode.allCases, id: \.self) { mode in
        let isSelected = viewModel.state.palette.coloringMode == mode
        Button {
          viewModel.setColoringMode(mode)
        } label: {
          Text(LocalizedStringKey(mode.displayName))
            .font(.system(size: 11, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(isSelected ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
              Capsule(style: .continuous)
                .fill(isSelected ? DesignTokens.Colors.primary.opacity(0.32) : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .padding(2)
    .background(
      Capsule(style: .continuous)
        .fill(Color.white.opacity(0.08))
        .overlay(
          Capsule(style: .continuous)
            .stroke(Color.white.opacity(0.14), lineWidth: 0.75)
        )
    )
    .fixedSize()
  }

  private var cycleSpeedButton: some View {
    Button {
      isSpeedPopoverPresented.toggle()
    } label: {
      Text(viewModel.formattedCycleSpeed)
        .font(DesignTokens.Typography.numeric)
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(isSpeedPopoverPresented ? DesignTokens.Colors.primary : DesignTokens.Colors.textPrimary)
        .padding(.horizontal, DesignTokens.Spacing.sm + 1)
        .padding(.vertical, DesignTokens.Spacing.xs + 1)
        .background(
          Capsule(style: .continuous)
            .fill(
              isSpeedPopoverPresented
                ? DesignTokens.Colors.primaryTint.opacity(0.85)
                : Color.white.opacity(0.08)
            )
            .overlay(
              Capsule(style: .continuous)
                .stroke(
                  isSpeedPopoverPresented ? DesignTokens.Colors.primary : Color.white.opacity(0.16),
                  lineWidth: 0.75
                )
            )
        )
        .fixedSize()
    }
    .buttonStyle(.plain)
    .accessibilityLabel("Cycle speed, \(viewModel.formattedCycleSpeed)")
    .help("Adjust colour cycle speed")
    .popover(isPresented: $isSpeedPopoverPresented, arrowEdge: .bottom) {
      VerticalCycleSpeedPopover(viewModel: viewModel)
        .presentationCompactAdaptation(.popover)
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

/// Compact vertical slider popover for adjusting colour cycle speed live while watching the canvas.
private struct VerticalCycleSpeedPopover: View {
  let viewModel: ExplorerViewModel

  private static let trackHeight: CGFloat = 132
  private static let minSpeed = PaletteSettings.cycleSpeedRange.lowerBound
  private static let maxSpeed = PaletteSettings.cycleSpeedRange.upperBound

  private var normalizedValue: Double {
    let clamped = min(max(viewModel.state.palette.cycleSpeed, Self.minSpeed), Self.maxSpeed)
    return (clamped - Self.minSpeed) / max(Self.maxSpeed - Self.minSpeed, 1e-6)
  }

  var body: some View {
    VStack(spacing: DesignTokens.Spacing.sm) {
      Text(viewModel.formattedCycleSpeed)
        .font(DesignTokens.Typography.numeric)
        .monospacedDigit()
        .foregroundStyle(DesignTokens.Colors.primary)

      verticalTrack
        .frame(width: 44, height: Self.trackHeight)
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { value in
              viewModel.setCycleSpeed(speedForLocationY(value.location.y), isEditing: true)
            }
            .onEnded { value in
              viewModel.setCycleSpeed(speedForLocationY(value.location.y), isEditing: false)
            }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cycle speed")
        .accessibilityValue(viewModel.formattedCycleSpeed)
        .accessibilityAdjustableAction { direction in
          let delta = direction == .increment ? 0.2 : -0.2
          viewModel.setCycleSpeed(viewModel.state.palette.cycleSpeed + delta, isEditing: false)
        }

      Text("0.2×")
        .font(.system(size: 10, weight: .medium, design: .monospaced))
        .foregroundStyle(.secondary)
    }
    .padding(.horizontal, DesignTokens.Spacing.sm)
    .padding(.vertical, DesignTokens.Spacing.md - 4)
    .frame(width: 60)
  }

  private var verticalTrack: some View {
    let fillHeight = CGFloat(normalizedValue) * Self.trackHeight
    let thumbY = Self.trackHeight - fillHeight

    return ZStack(alignment: .bottom) {
      Capsule(style: .continuous)
        .fill(Color.white.opacity(0.18))
        .frame(width: 6, height: Self.trackHeight)

      Capsule(style: .continuous)
        .fill(DesignTokens.Colors.primary)
        .frame(width: 6, height: max(6, fillHeight))

      Circle()
        .fill(Color.white)
        .frame(width: 18, height: 18)
        .shadow(color: Color.black.opacity(0.35), radius: 4, x: 0, y: 2)
        .position(x: 22, y: min(max(9, thumbY), Self.trackHeight - 9))
    }
  }

  private func speedForLocationY(_ locationY: CGFloat) -> Double {
    let fraction = 1.0 - min(max(Double(locationY / Self.trackHeight), 0.0), 1.0)
    let raw = Self.minSpeed + fraction * (Self.maxSpeed - Self.minSpeed)
    return (raw * 10.0).rounded() / 10.0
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
