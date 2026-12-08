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
    NavigationStack {
      ZStack {
        if viewModel.isMetalAvailable {
          FractalCanvas(viewModel: viewModel)
            .ignoresSafeArea()

          canvasOverlays
            .opacity(viewModel.state.isPureCanvas ? 0 : 1)
            .allowsHitTesting(!viewModel.state.isPureCanvas)
            .animation(.easeInOut(duration: 0.2), value: viewModel.state.isPureCanvas)
        } else {
          RenderErrorView()
        }
      }
      .background(DesignTokens.Colors.background.ignoresSafeArea())
      .toolbar {
        if viewModel.isMetalAvailable {
          explorerToolbar
        }
      }
      #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbarVisibility(viewModel.state.isPureCanvas ? .hidden : .visible, for: .navigationBar)
      #else
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .toolbarVisibility(viewModel.state.isPureCanvas ? .hidden : .visible, for: .windowToolbar)
      #endif
      .sheet(
        isPresented: Binding(
          get: { usesCompactSheet && viewModel.state.isControlsOpen },
          set: { viewModel.setControlsOpen($0) }
        )
      ) {
        let defaultDetent = PresentationDetent.height(550)
        ControlsPanel(viewModel: viewModel, showsCloseButton: true)
          .presentationDetents([defaultDetent, .large])
          .presentationDragIndicator(.visible)
          .presentationBackgroundInteraction(.enabled(upThrough: defaultDetent))
          .presentationBackground(DesignTokens.Colors.background)
      }
      .inspector(
        isPresented: Binding(
          get: { !usesCompactSheet && viewModel.state.isControlsOpen },
          set: { viewModel.setControlsOpen($0) }
        )
      ) {
        ControlsPanel(viewModel: viewModel, showsCloseButton: false)
          .inspectorColumnWidth(min: 280, ideal: 300, max: 340)
      }
    }
    .tint(DesignTokens.Colors.primary)
  }

  @ToolbarContentBuilder
  private var explorerToolbar: some ToolbarContent {
    ToolbarItem(placement: .principal) {
      FractalSwitcher(
        activeFractal: Binding(
          get: { viewModel.state.activeFractal },
          set: { viewModel.switchFractal(to: $0) }
        )
      )
    }

    ToolbarItemGroup(placement: .primaryAction) {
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

  private var showsJuliaOverlay: Bool {
    viewModel.state.activeFractal == .julia && !viewModel.state.isControlsOpen
  }

  private var canvasOverlays: some View {
    ZStack {
      VStack {
        if viewModel.isZoomLimitToastVisible {
          ZoomLimitToast()
            .padding(.top, DesignTokens.Spacing.sm)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .transition(.opacity.combined(with: .move(edge: .top)))
        }
        Spacer(minLength: 0)
      }
      .animation(.easeInOut(duration: 0.2), value: viewModel.isZoomLimitToastVisible)

      VStack(spacing: DesignTokens.Spacing.sm) {
        Spacer(minLength: 0)

        HStack {
          ZoomReadout(
            formattedZoom: viewModel.formattedZoom,
            isSharpening: viewModel.isSharpening
          )
          Spacer(minLength: 0)
        }
        .padding(.horizontal, DesignTokens.Spacing.md)

        if showsJuliaOverlay {
          JuliaOverlayBar(viewModel: viewModel)
            .frame(maxWidth: 460)
            .padding(.horizontal, DesignTokens.Spacing.md)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .padding(.bottom, DesignTokens.Spacing.md)
      .animation(.easeInOut(duration: 0.2), value: showsJuliaOverlay)
    }
  }
}

struct FractalSwitcher: View {
  @Binding var activeFractal: FractalKind

  var body: some View {
    Picker("Fractal", selection: $activeFractal) {
      ForEach(FractalKind.allCases, id: \.self) { kind in
        Text(LocalizedStringKey(kind.displayName))
          .tag(kind)
      }
    }
    .pickerStyle(.segmented)
    .labelsHidden()
    .frame(minWidth: 212, idealWidth: 216)
  }
}

struct StepBackButton: View {
  let isEnabled: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Step Back", systemImage: "arrow.uturn.backward")
    }
    .disabled(!isEnabled)
    .help("Step Back")
  }
}

struct ResetViewButton: View {
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Reset View", systemImage: "arrow.counterclockwise")
    }
    .help("Reset View")
  }
}

struct ControlsToggleButton: View {
  let isOpen: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Label("Toggle Controls", systemImage: "slider.horizontal.3")
    }
    .symbolVariant(isOpen ? .circle.fill : .none)
    .help("Toggle Controls")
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
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.sm)
    .glassEffect(.regular, in: .capsule)
  }
}

struct JuliaOverlayBar: View {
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
    VStack(spacing: DesignTokens.Spacing.sm) {
      JuliaPresetPicker(
        activePreset: viewModel.state.matchingJuliaPreset,
        onSelect: { preset in
          viewModel.selectJuliaPreset(preset)
        }
      )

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
      .padding(.horizontal, DesignTokens.Spacing.md)
    }
    .padding(.vertical, DesignTokens.Spacing.md)
    .background(
      RoundedRectangle(cornerRadius: 24, style: .continuous)
        .fill(DesignTokens.Colors.background.opacity(0.68))
    )
    .glassEffect(.regular, in: .rect(cornerRadius: 24))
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
        .frame(width: 22, alignment: .leading)

      Slider(
        value: value,
        in: FractalMath.juliaParameterRange,
        step: 0.001,
        onEditingChanged: onEditingChanged
      )
      .tint(DesignTokens.Colors.primary)

      Text(formattedValue)
        .font(DesignTokens.Typography.numeric)
        .monospacedDigit()
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .frame(width: 74, alignment: .trailing)
    }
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
        .multilineTextAlignment(.center)
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.sm)
    .glassEffect(.regular, in: .capsule)
  }
}

struct RenderErrorView: View {
  var body: some View {
    ContentUnavailableView {
      Label("Hardware Graphics Required", systemImage: "exclamationmark.triangle")
        .foregroundStyle(DesignTokens.Colors.error)
    } description: {
      Text(
        """
        Fractalis could not initialize a Metal GPU pipeline on this device. \
        Hardware graphics support is required to render fractals smoothly.
        """
      )
    }
  }
}
