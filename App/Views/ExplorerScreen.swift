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
          explorerCanvasArea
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
          set: { viewModel.setControlsOpen($0, isCompactSheet: usesCompactSheet) }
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
          set: { viewModel.setControlsOpen($0, isCompactSheet: usesCompactSheet) }
        )
      ) {
        ControlsPanel(viewModel: viewModel, showsCloseButton: false)
          .inspectorColumnWidth(min: 280, ideal: 300, max: 340)
      }
      .sheet(
        isPresented: Binding(
          get: { viewModel.isChaosInfoSheetPresented },
          set: { viewModel.isChaosInfoSheetPresented = $0 }
        )
      ) {
        ChaosInfoSheet()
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
        viewModel.toggleControls(isCompactSheet: usesCompactSheet)
      }
    }
  }

  private var showsLinkedMode: Bool {
    viewModel.state.isMandelbrotToJuliaActive && viewModel.state.activeFractal == .mandelbrot
  }

  private var showsPaletteOverlay: Bool {
    viewModel.state.isPaletteBarOpen
  }

  private var showsJuliaOverlay: Bool {
    viewModel.state.activeFractal == .julia && !viewModel.state.isControlsOpen && !viewModel.state.isPaletteBarOpen
  }

  private var showsChaosOverlay: Bool {
    viewModel.state.activeFractal == .chaos && !viewModel.state.isControlsOpen && !viewModel.state.isPaletteBarOpen
  }

  private var showsChaosFrames: Bool {
    viewModel.state.activeFractal == .chaos && viewModel.state.isEditingChaosFrames
  }

  private var explorerCanvasArea: some View {
    GeometryReader { screenProxy in
      let isWideLayout = screenProxy.size.width >= 560 || isCompactHeight
      let showsSplitPane = showsLinkedMode && isWideLayout
      let showsPiPCard = showsLinkedMode && !isWideLayout && !viewModel.state.isControlsOpen

      HStack(spacing: 0) {
        ZStack {
          FractalCanvas(snapshot: viewModel.renderSnapshot, viewModel: viewModel)
            .ignoresSafeArea()

          if showsChaosFrames {
            ChaosCopyFramesOverlay(viewModel: viewModel)
              .ignoresSafeArea()
          }

          if showsLinkedMode {
            LinkedCrosshairReticle(viewModel: viewModel)
              .ignoresSafeArea()
          }

          if showsPiPCard {
            LinkedJuliaPiPCard(
              viewModel: viewModel,
              containerSize: screenProxy.size,
              bottomClearance: showsPaletteOverlay ? 250 : 84
            )
            .transition(.scale(scale: 0.88).combined(with: .opacity))
          }

          canvasOverlays(isWideLayout: isWideLayout && !showsSplitPane)
            .opacity(viewModel.state.isPureCanvas ? 0 : 1)
            .allowsHitTesting(!viewModel.state.isPureCanvas)
            .animation(.easeInOut(duration: 0.2), value: viewModel.state.isPureCanvas)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)

        if showsSplitPane {
          LinkedJuliaSplitPane(viewModel: viewModel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.move(edge: .trailing).combined(with: .opacity))
        }
      }
      .animation(.easeInOut(duration: 0.22), value: showsSplitPane)
      .animation(.easeInOut(duration: 0.2), value: showsPiPCard)
    }
  }

  private func canvasOverlays(isWideLayout: Bool) -> some View {
    VStack(spacing: DesignTokens.Spacing.sm) {
      Spacer(minLength: 0)

      if isWideLayout {
        wideBottomOverlay
      } else {
        compactBottomOverlay
      }
    }
    .padding(.bottom, isCompactHeight ? DesignTokens.Spacing.sm : DesignTokens.Spacing.md)
    .animation(.easeInOut(duration: 0.2), value: showsJuliaOverlay)
    .animation(.easeInOut(duration: 0.2), value: showsChaosOverlay)
    .animation(.easeInOut(duration: 0.2), value: showsPaletteOverlay)
    .animation(.easeInOut(duration: 0.18), value: viewModel.isChaosLegendVisible)
  }

  private var wideBottomOverlay: some View {
    HStack(alignment: .bottom, spacing: DesignTokens.Spacing.md) {
      ZoomReadout(
        formattedZoom: viewModel.formattedZoom,
        isSharpening: viewModel.isSharpening,
        deepRenderProgress: viewModel.deepRenderProgress
      )

      Spacer(minLength: 0)

      if showsPaletteOverlay {
        PaletteOverlayBar(
          viewModel: viewModel,
          usesSideBySideSliders: isCompactHeight,
          onClose: { viewModel.setPaletteBarOpen(false, isCompactSheet: usesCompactSheet) }
        )
        .frame(maxWidth: isCompactHeight ? 600 : 440)
        .transition(.move(edge: .bottom).combined(with: .opacity))
      } else if showsJuliaOverlay {
        JuliaOverlayBar(viewModel: viewModel, usesSideBySideSliders: isCompactHeight)
          .frame(maxWidth: isCompactHeight ? 590 : 440)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      } else if showsChaosOverlay {
        chaosOverlayStack
          .frame(maxWidth: isCompactHeight ? 540 : 440)
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }

      Spacer(minLength: 0)

      bottomRightButtons
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
  }

  @ViewBuilder
  private var compactBottomOverlay: some View {
    HStack(alignment: .center) {
      ZoomReadout(
        formattedZoom: viewModel.formattedZoom,
        isSharpening: viewModel.isSharpening,
        deepRenderProgress: viewModel.deepRenderProgress
      )
      Spacer(minLength: 0)
      bottomRightButtons
    }
    .padding(.horizontal, DesignTokens.Spacing.md)

    if showsPaletteOverlay {
      PaletteOverlayBar(
        viewModel: viewModel,
        usesSideBySideSliders: false,
        onClose: { viewModel.setPaletteBarOpen(false, isCompactSheet: usesCompactSheet) }
      )
      .padding(.horizontal, DesignTokens.Spacing.md)
      .transition(.move(edge: .bottom).combined(with: .opacity))
    } else if showsJuliaOverlay {
      JuliaOverlayBar(viewModel: viewModel, usesSideBySideSliders: false)
        .padding(.horizontal, DesignTokens.Spacing.md)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    } else if showsChaosOverlay {
      chaosOverlayStack
        .padding(.horizontal, DesignTokens.Spacing.md)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
  }

  private var chaosOverlayStack: some View {
    VStack(spacing: DesignTokens.Spacing.sm) {
      if showsChaosFrames && viewModel.isChaosLegendVisible {
        ChaosFrameLegendPill {
          viewModel.toggleChaosLegend()
        }
        .transition(.scale(scale: 0.94).combined(with: .opacity))
      }
      ChaosOverlayBar(viewModel: viewModel)
    }
  }

  private var bottomRightButtons: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      if viewModel.state.activeFractal == .mandelbrot {
        MandelbrotToJuliaToggleButton(isActive: viewModel.state.isMandelbrotToJuliaActive) {
          viewModel.toggleMandelbrotToJulia()
        }
      }

      PaletteToggleButton(isOpen: viewModel.state.isPaletteBarOpen) {
        viewModel.togglePaletteBar(isCompactSheet: usesCompactSheet)
      }
    }
  }
}

struct FractalSwitcher: View {
  @Binding var activeFractal: FractalKind
  @Namespace private var selectionNamespace

  var body: some View {
    #if os(iOS)
      HStack(spacing: 2) {
        ForEach(FractalKind.allCases, id: \.self) { kind in
          let isSelected = activeFractal == kind
          Button {
            withAnimation(.snappy(duration: 0.22)) {
              activeFractal = kind
            }
          } label: {
            Text(LocalizedStringKey(kind.displayName))
              .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
              .foregroundStyle(isSelected ? DesignTokens.Colors.textPrimary : DesignTokens.Colors.textSecondary)
              .padding(.horizontal, 10)
              .padding(.vertical, 6)
              .background {
                if isSelected {
                  Capsule(style: .continuous)
                    .fill(Color.white.opacity(0.16))
                    .matchedGeometryEffect(id: "fractalSegment", in: selectionNamespace)
                }
              }
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(isSelected ? .isSelected : [])
        }
      }
      .padding(3)
      .glassEffect(.regular, in: .capsule)
      .fixedSize(horizontal: true, vertical: false)
    #else
      Picker("Fractal", selection: $activeFractal) {
        ForEach(FractalKind.allCases, id: \.self) { kind in
          Text(LocalizedStringKey(kind.displayName))
            .tag(kind)
        }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .frame(minWidth: 232, idealWidth: 244)
    #endif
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
  let deepRenderProgress: Double?

  @State private var isPulsing = false

  private var showsDot: Bool {
    isSharpening || deepRenderProgress != nil
  }

  var body: some View {
    HStack(spacing: DesignTokens.Spacing.sm) {
      if showsDot {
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

      if let progress = deepRenderProgress {
        Text("\(Int((min(max(progress, 0.0), 1.0) * 100.0).rounded()))%")
          .font(DesignTokens.Typography.numeric)
          .monospacedDigit()
          .foregroundStyle(.secondary)
          .transition(.opacity)
      }
    }
    .padding(.horizontal, DesignTokens.Spacing.md)
    .padding(.vertical, DesignTokens.Spacing.sm)
    .glassEffect(.regular, in: .capsule)
    .animation(.easeInOut(duration: 0.2), value: deepRenderProgress != nil)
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
