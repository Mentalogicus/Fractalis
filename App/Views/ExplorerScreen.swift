import FractalisCore
import SwiftUI

struct ExplorerScreen: View {
  let viewModel: ExplorerViewModel

  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
  #endif

  private var usesCompactSheet: Bool {
    #if os(iOS)
      horizontalSizeClass == .compact
    #else
      false
    #endif
  }

  var body: some View {
    GeometryReader { proxy in
      ZStack {
        if viewModel.isMetalAvailable {
          FractalCanvas(viewModel: viewModel)
            .ignoresSafeArea()

          chromeOverlay(containerSize: proxy.size)
            .opacity(viewModel.state.isPureCanvas ? 0 : 1)
            .allowsHitTesting(!viewModel.state.isPureCanvas)
            .animation(.easeInOut(duration: 0.2), value: viewModel.state.isPureCanvas)
        } else {
          RenderErrorView()
        }
      }
      .background(DesignTokens.Colors.background.ignoresSafeArea())
    }
  }

  @ViewBuilder
  private func chromeOverlay(containerSize: CGSize) -> some View {
    let inspectorWidth: CGFloat = 300
    let toastRightPadding: CGFloat =
      (!usesCompactSheet && viewModel.state.isControlsOpen)
      ? (inspectorWidth + DesignTokens.Spacing.md)
      : 0

    ZStack(alignment: .top) {
      VStack(spacing: DesignTokens.Spacing.sm) {
        TopFloatingBar(viewModel: viewModel)
          .padding(.horizontal, DesignTokens.Spacing.md)
          .padding(.top, DesignTokens.Spacing.md)

        if viewModel.isZoomLimitToastVisible {
          ZoomLimitToast()
            .padding(.horizontal, DesignTokens.Spacing.lg)
            .padding(.trailing, toastRightPadding)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }

        Spacer(minLength: 0)
      }
      .animation(.easeInOut(duration: 0.2), value: viewModel.isZoomLimitToastVisible)

      // Bottom-left ZoomReadout
      VStack {
        Spacer(minLength: 0)
        HStack {
          ZoomReadout(
            formattedZoom: viewModel.formattedZoom,
            isSharpening: viewModel.isSharpening
          )
          Spacer(minLength: 0)
        }
        .padding(.leading, DesignTokens.Spacing.md)
        .padding(
          .bottom,
          usesCompactSheet && viewModel.state.isControlsOpen
            ? (containerSize.height * 0.5 + DesignTokens.Spacing.sm)
            : DesignTokens.Spacing.md
        )
      }
      .animation(.easeInOut(duration: 0.2), value: viewModel.state.isControlsOpen)

      // Responsive ControlsPanel
      if viewModel.state.isControlsOpen {
        controlsOverlay(containerSize: containerSize, inspectorWidth: inspectorWidth)
      }
    }
    .animation(.easeInOut(duration: 0.2), value: viewModel.state.isControlsOpen)
  }

  @ViewBuilder
  private func controlsOverlay(containerSize: CGSize, inspectorWidth: CGFloat) -> some View {
    if usesCompactSheet {
      VStack {
        Spacer(minLength: 0)
        ControlsPanel(viewModel: viewModel, isCompactSheet: true)
          .frame(maxWidth: .infinity)
          .frame(height: max(280, containerSize.height * 0.5))
      }
      .ignoresSafeArea(edges: .bottom)
      .transition(.move(edge: .bottom).combined(with: .opacity))
    } else {
      HStack {
        Spacer(minLength: 0)
        ControlsPanel(viewModel: viewModel, isCompactSheet: false)
          .frame(width: inspectorWidth)
          .padding(.top, 84)
          .padding(.trailing, DesignTokens.Spacing.md)
          .padding(.bottom, DesignTokens.Spacing.md)
      }
      .transition(.move(edge: .trailing).combined(with: .opacity))
    }
  }
}

struct TopFloatingBar: View {
  let viewModel: ExplorerViewModel

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      FractalSwitcher(
        activeFractal: viewModel.state.activeFractal,
        onSelect: { kind in
          viewModel.switchFractal(to: kind)
        }
      )

      Spacer(minLength: DesignTokens.Spacing.sm)

      HStack(spacing: DesignTokens.Spacing.xs) {
        StepBackButton(isEnabled: viewModel.state.canStepBack) {
          viewModel.stepBack()
        }

        ResetViewButton {
          viewModel.resetView()
        }

        ControlsToggleButton(isOpen: viewModel.state.isControlsOpen) {
          viewModel.toggleControls()
        }
      }
    }
    .padding(DesignTokens.Spacing.sm)
    .fractalisGlassSurface(cornerRadius: DesignTokens.Radius.md)
  }
}

struct FractalSwitcher: View {
  let activeFractal: FractalKind
  let onSelect: (FractalKind) -> Void

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.xs) {
      ForEach(FractalKind.allCases, id: \.self) { kind in
        let isSelected = kind == activeFractal
        Button {
          onSelect(kind)
        } label: {
          Text(LocalizedStringKey(kind.displayName))
            .font(DesignTokens.Typography.body.weight(.medium))
            .foregroundStyle(
              isSelected ? DesignTokens.Colors.primary : DesignTokens.Colors.textSecondary
            )
            .padding(.horizontal, DesignTokens.Spacing.md)
            .frame(minHeight: DesignTokens.Ergonomics.minTouchTarget)
            .background(
              RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .fill(isSelected ? DesignTokens.Colors.primaryTint : Color.clear)
            )
            .overlay(
              RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
                .strokeBorder(
                  isSelected ? DesignTokens.Colors.primary.opacity(0.28) : Color.clear,
                  lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
      }
    }
    .padding(DesignTokens.Spacing.xs)
    .background(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
        .fill(DesignTokens.Colors.border.opacity(0.35))
    )
  }
}

struct StepBackButton: View {
  let isEnabled: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "arrow.uturn.backward")
        .font(DesignTokens.Typography.body.weight(.medium))
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .frame(
          width: DesignTokens.Ergonomics.minTouchTarget,
          height: DesignTokens.Ergonomics.minTouchTarget
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(!isEnabled)
    .opacity(isEnabled ? 1.0 : 0.4)
    .help("Step Back")
    .accessibilityLabel("Step Back")
  }
}

struct ResetViewButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "arrow.counterclockwise")
        .font(DesignTokens.Typography.body.weight(.medium))
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .frame(
          width: DesignTokens.Ergonomics.minTouchTarget,
          height: DesignTokens.Ergonomics.minTouchTarget
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("Reset View")
    .accessibilityLabel("Reset View")
  }
}

struct ControlsToggleButton: View {
  let isOpen: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "slider.horizontal.3")
        .font(DesignTokens.Typography.body.weight(.medium))
        .foregroundStyle(isOpen ? DesignTokens.Colors.primary : DesignTokens.Colors.textPrimary)
        .frame(
          width: DesignTokens.Ergonomics.minTouchTarget,
          height: DesignTokens.Ergonomics.minTouchTarget
        )
        .background(
          RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
            .fill(isOpen ? DesignTokens.Colors.primaryTint : Color.clear)
        )
        .overlay(
          RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous)
            .strokeBorder(
              isOpen ? DesignTokens.Colors.primary.opacity(0.28) : Color.clear,
              lineWidth: 1
            )
        )
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .help("Toggle Controls")
    .accessibilityLabel("Toggle Controls")
  }
}

struct ZoomReadout: View {
  let formattedZoom: String
  let isSharpening: Bool

  @State private var isPulsing = false

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      if isSharpening {
        Circle()
          .fill(DesignTokens.Colors.primary)
          .frame(width: 8, height: 8)
          .scaleEffect(isPulsing ? 1.12 : 0.85)
          .opacity(isPulsing ? 1.0 : 0.35)
          .onAppear {
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) {
              isPulsing = true
            }
          }
          .onDisappear {
            isPulsing = false
          }
      }

      Text(formattedZoom)
        .font(DesignTokens.Typography.numeric)
        .monospacedDigit()
        .foregroundStyle(DesignTokens.Colors.textPrimary)
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.sm)
    .fractalisGlassSurface(cornerRadius: DesignTokens.Radius.md)
  }
}

struct ZoomLimitToast: View {
  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      Circle()
        .fill(DesignTokens.Colors.primary)
        .frame(width: 8, height: 8)

      Text("Maximum zoom for this version reached — deep zoom coming soon.")
        .font(DesignTokens.Typography.caption)
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .multilineTextAlignment(.center)
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.sm)
    .fractalisGlassSurface(cornerRadius: DesignTokens.Radius.md)
  }
}

struct RenderErrorView: View {
  var body: some View {
    VStack(spacing: DesignTokens.Spacing.md) {
      ZStack {
        RoundedRectangle(cornerRadius: DesignTokens.Radius.md, style: .continuous)
          .fill(DesignTokens.Colors.error.opacity(0.14))
          .frame(width: 52, height: 52)

        Image(systemName: "exclamationmark.circle")
          .font(DesignTokens.Typography.title)
          .foregroundStyle(DesignTokens.Colors.error)
      }

      Text("Hardware Graphics Required")
        .font(DesignTokens.Typography.heading)
        .foregroundStyle(DesignTokens.Colors.textPrimary)

      Text(
        """
        Fractalis could not initialize a Metal GPU pipeline on this device. \
        Hardware graphics support is required to render fractals smoothly.
        """
      )
      .font(DesignTokens.Typography.body)
      .foregroundStyle(DesignTokens.Colors.textSecondary)
      .multilineTextAlignment(.center)
    }
    .padding(DesignTokens.Spacing.lg)
    .frame(maxWidth: 400)
    .background(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
        .fill(DesignTokens.Colors.surface)
    )
    .overlay(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
        .strokeBorder(DesignTokens.Colors.border, lineWidth: 1)
    )
    .padding(DesignTokens.Spacing.lg)
  }
}
