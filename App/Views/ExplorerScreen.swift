import FractalisCore
import SwiftUI

struct ExplorerScreen: View {
  let viewModel: ExplorerViewModel

  #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
  #endif

  private var usesCompactSheet: Bool {
    #if os(iOS)
      horizontalSizeClass == .compact
    #else
      false
    #endif
  }

  private var isCompactHeight: Bool {
    #if os(iOS)
      verticalSizeClass == .compact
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
    GeometryReader { proxy in
      let isWideLayout = proxy.size.width >= 560 || isCompactHeight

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

          if isWideLayout {
            HStack(alignment: .bottom, spacing: DesignTokens.Spacing.md) {
              ZoomReadout(
                formattedZoom: viewModel.formattedZoom,
                isSharpening: viewModel.isSharpening
              )

              if showsJuliaOverlay {
                Spacer(minLength: 0)
                JuliaOverlayBar(
                  viewModel: viewModel,
                  usesSideBySideSliders: isCompactHeight
                )
                .frame(maxWidth: isCompactHeight ? 580 : 440)
                .transition(.move(edge: .bottom).combined(with: .opacity))
              }

              Spacer(minLength: 0)
            }
            .padding(.horizontal, DesignTokens.Spacing.md)
          } else {
            HStack {
              ZoomReadout(
                formattedZoom: viewModel.formattedZoom,
                isSharpening: viewModel.isSharpening
              )
              Spacer(minLength: 0)
            }
            .padding(.horizontal, DesignTokens.Spacing.md)

            if showsJuliaOverlay {
              JuliaOverlayBar(viewModel: viewModel, usesSideBySideSliders: false)
                .padding(.horizontal, DesignTokens.Spacing.md)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
          }
        }
        .padding(.bottom, isCompactHeight ? DesignTokens.Spacing.sm : DesignTokens.Spacing.md)
        .animation(.easeInOut(duration: 0.2), value: showsJuliaOverlay)
      }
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
      HStack {
        presetMenu
        Spacer(minLength: 0)
      }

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
    #if os(iOS)
      presetPillLabel
        .accessibilityHidden(true)
        .overlay {
          Menu {
            presetMenuItems
          } label: {
            Color.clear
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .contentShape(Capsule())
          }
          .buttonStyle(.plain)
          .menuIndicator(.hidden)
          .accessibilityLabel("Julia preset, \(activePresetTitle)")
        }
    #else
      Menu {
        presetMenuItems
      } label: {
        presetPillLabel
      }
      .menuStyle(.borderlessButton)
      .menuIndicator(.hidden)
      .fixedSize()
    #endif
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

  private var presetPillLabel: some View {
    HStack(spacing: DesignTokens.Spacing.xs) {
      Image(systemName: "sparkles")
        .font(DesignTokens.Typography.caption)

      ZStack(alignment: .leading) {
        ForEach(JuliaPreset.curated) { preset in
          Text(preset.name)
            .font(DesignTokens.Typography.caption.weight(.semibold))
            .lineLimit(1)
            .hidden()
            .accessibilityHidden(true)
        }

        Text(activePresetTitle)
          .font(DesignTokens.Typography.caption.weight(.semibold))
          .lineLimit(1)
          .contentTransition(.identity)
      }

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
          valueWidth: 66,
          onEditingChanged: { editing in
            viewModel.setJuliaReal(viewModel.state.juliaReal, isEditing: editing)
          }
        )

        compactSliderRow(
          label: "cᵧ",
          formattedValue: viewModel.formattedJuliaImag,
          value: imagBinding,
          valueWidth: 66,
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
          valueWidth: 74,
          onEditingChanged: { editing in
            viewModel.setJuliaReal(viewModel.state.juliaReal, isEditing: editing)
          }
        )

        compactSliderRow(
          label: "cᵧ",
          formattedValue: viewModel.formattedJuliaImag,
          value: imagBinding,
          valueWidth: 74,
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
    valueWidth: CGFloat,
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

      Text(formattedValue)
        .font(DesignTokens.Typography.numeric)
        .monospacedDigit()
        .foregroundStyle(DesignTokens.Colors.textPrimary)
        .frame(width: valueWidth, alignment: .trailing)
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
