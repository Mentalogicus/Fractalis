import FractalisCore
import SwiftUI

enum LinkedJuliaPiPCorner: CaseIterable, Equatable {
  case topLeft
  case topRight
  case bottomLeft
  case bottomRight
}

struct MandelbrotToJuliaToggleButton: View {
  let isActive: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: "sparkles")
        .font(.body.weight(.medium))
        .foregroundStyle(isActive ? DesignTokens.Colors.primary : DesignTokens.Colors.textPrimary)
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .glassEffect(.regular, in: .circle)
    .accessibilityLabel(isActive ? "Close Mandelbrot to Julia" : "Open Mandelbrot to Julia")
    .help("Mandelbrot to Julia")
  }
}

/// High-contrast glowing crosshair reticle positioned over the Mandelbrot canvas at the exact
/// arbitrary-precision `(linkedJuliaRealBig, linkedJuliaImagBig)` point.
struct LinkedCrosshairReticle: View {
  let viewModel: ExplorerViewModel

  @State private var isDragging = false

  var body: some View {
    GeometryReader { proxy in
      let canvasSize = Size2D(width: Double(proxy.size.width), height: Double(proxy.size.height))
      let screenPt = viewModel.linkedReticleScreenPoint(in: canvasSize)
      let clampedX = min(max(24.0, screenPt.x), max(24.0, canvasSize.width - 24.0))
      let clampedY = min(max(24.0, screenPt.y), max(24.0, canvasSize.height - 24.0))

      reticleGraphic
        .scaleEffect(isDragging ? 1.15 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isDragging)
        .frame(width: 56, height: 56)
        .contentShape(Circle())
        .position(x: clampedX, y: clampedY)
        .gesture(
          DragGesture(minimumDistance: 0, coordinateSpace: .named("mandelbrotCanvas"))
            .onChanged { value in
              isDragging = true
              let nextX = min(max(20.0, Double(value.location.x)), max(20.0, canvasSize.width - 20.0))
              let nextY = min(max(20.0, Double(value.location.y)), max(20.0, canvasSize.height - 20.0))
              viewModel.setLinkedJuliaPoint(at: Point2D(x: nextX, y: nextY), viewportSize: canvasSize)
            }
            .onEnded { _ in
              isDragging = false
            }
        )
        .accessibilityLabel("Julia seed crosshair")
    }
    .coordinateSpace(name: "mandelbrotCanvas")
  }

  private var reticleGraphic: some View {
    ZStack {
      // Dark outer halo for contrast on bright filaments
      Circle()
        .stroke(Color.black.opacity(0.75), lineWidth: 5)
        .frame(width: 28, height: 28)

      // Accent ring
      Circle()
        .stroke(DesignTokens.Colors.primary, lineWidth: 2)
        .frame(width: 28, height: 28)
        .shadow(color: DesignTokens.Colors.primary.opacity(0.7), radius: 6)

      // Four short cardinal ticks
      Group {
        Capsule().frame(width: 2, height: 7).offset(y: -18)
        Capsule().frame(width: 2, height: 7).offset(y: 18)
        Capsule().frame(width: 7, height: 2).offset(x: -18)
        Capsule().frame(width: 7, height: 2).offset(x: 18)
      }
      .foregroundStyle(DesignTokens.Colors.primary)
      .shadow(color: Color.black.opacity(0.85), radius: 2)

      // Crisp center dot
      Circle()
        .fill(Color.white)
        .frame(width: 4, height: 4)
        .shadow(color: Color.black.opacity(0.9), radius: 2)
    }
  }
}

/// Draggable, corner-snapping 164×164 pt live Julia preview card for compact iPhone portrait mode.
struct LinkedJuliaPiPCard: View {
  let viewModel: ExplorerViewModel
  let containerSize: CGSize
  let bottomClearance: CGFloat

  private static let cardSize: CGFloat = 164
  private static let margin: CGFloat = 16
  private static let topClearance: CGFloat = 12

  @State private var corner: LinkedJuliaPiPCorner = .topRight
  @State private var dragOffset: CGSize = .zero

  private var anchorCenter: CGPoint {
    let half = Self.cardSize * 0.5
    let minX = Self.margin + half
    let maxX = max(minX, containerSize.width - Self.margin - half)
    let minY = Self.topClearance + half
    let maxY = max(minY, containerSize.height - bottomClearance - half)

    switch corner {
    case .topLeft: return CGPoint(x: minX, y: minY)
    case .topRight: return CGPoint(x: maxX, y: minY)
    case .bottomLeft: return CGPoint(x: minX, y: maxY)
    case .bottomRight: return CGPoint(x: maxX, y: maxY)
    }
  }

  private var liveCenter: CGPoint {
    let half = Self.cardSize * 0.5
    let minX = Self.margin + half
    let maxX = max(minX, containerSize.width - Self.margin - half)
    let minY = Self.topClearance + half
    let maxY = max(minY, containerSize.height - bottomClearance - half)

    return CGPoint(
      x: min(maxX, max(minX, anchorCenter.x + dragOffset.width)),
      y: min(maxY, max(minY, anchorCenter.y + dragOffset.height))
    )
  }

  var body: some View {
    ZStack {
      LinkedJuliaPreviewCanvas(snapshot: viewModel.linkedJuliaSnapshot, viewModel: viewModel)
        .contentShape(Rectangle())
        .onTapGesture {
          viewModel.openLinkedJuliaFullScreen()
        }

      VStack {
        HStack {
          miniCircleButton(systemImage: "xmark", label: "Close live Julia") {
            viewModel.setMandelbrotToJuliaActive(false)
          }
          Spacer()
          miniCircleButton(
            systemImage: "arrow.up.left.and.arrow.down.right",
            label: "Explore Julia full screen"
          ) {
            viewModel.openLinkedJuliaFullScreen()
          }
        }
        .padding(DesignTokens.Spacing.sm)
        .background(
          LinearGradient(
            colors: [Color.black.opacity(0.62), Color.clear],
            startPoint: .top,
            endPoint: .bottom
          )
        )

        Spacer()

        Text(viewModel.formattedLinkedJuliaC)
          .font(.system(size: 11, weight: .medium, design: .monospaced))
          .monospacedDigit()
          .lineLimit(1)
          .foregroundStyle(Color.white)
          .frame(maxWidth: .infinity)
          .padding(.horizontal, DesignTokens.Spacing.sm)
          .padding(.top, 12)
          .padding(.bottom, 6)
          .background(
            LinearGradient(
              colors: [Color.clear, Color.black.opacity(0.78)],
              startPoint: .top,
              endPoint: .bottom
            )
          )
          .allowsHitTesting(false)
      }
    }
    .frame(width: Self.cardSize, height: Self.cardSize)
    .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: DesignTokens.Radius.lg, style: .continuous)
        .stroke(DesignTokens.Colors.primary.opacity(0.6), lineWidth: 1.5)
    )
    .shadow(color: Color.black.opacity(0.55), radius: 16, x: 0, y: 8)
    .position(liveCenter)
    .gesture(
      DragGesture(minimumDistance: 6)
        .onChanged { value in
          dragOffset = value.translation
        }
        .onEnded { value in
          let projectedX = anchorCenter.x + value.predictedEndTranslation.width
          let projectedY = anchorCenter.y + value.predictedEndTranslation.height
          let isLeft = projectedX < containerSize.width * 0.5
          let isTop = projectedY < containerSize.height * 0.5
          let target: LinkedJuliaPiPCorner =
            switch (isLeft, isTop) {
            case (true, true): .topLeft
            case (false, true): .topRight
            case (true, false): .bottomLeft
            case (false, false): .bottomRight
            }
          withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            corner = target
            dragOffset = .zero
          }
        }
    )
  }

  private func miniCircleButton(
    systemImage: String,
    label: LocalizedStringKey,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Image(systemName: systemImage)
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(Color.white)
        .frame(width: 26, height: 26)
        .background(Circle().fill(DesignTokens.Colors.surface.opacity(0.78)))
        .overlay(Circle().stroke(Color.white.opacity(0.22), lineWidth: 0.75))
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(label)
  }
}

/// Right-hand 50% live Julia preview pane for iPhone landscape, iPad, and macOS split-screen mode.
struct LinkedJuliaSplitPane: View {
  let viewModel: ExplorerViewModel

  var body: some View {
    ZStack {
      LinkedJuliaPreviewCanvas(snapshot: viewModel.linkedJuliaSnapshot, viewModel: viewModel)
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture {
          viewModel.openLinkedJuliaFullScreen()
        }

      VStack {
        HStack(spacing: DesignTokens.Spacing.sm) {
          HStack(spacing: DesignTokens.Spacing.xs + 2) {
            Text("Julia")
              .font(DesignTokens.Typography.caption.weight(.semibold))
              .foregroundStyle(.secondary)
            Text(viewModel.formattedLinkedJuliaC)
              .font(DesignTokens.Typography.numeric)
              .monospacedDigit()
              .lineLimit(1)
              .minimumScaleFactor(0.8)
          }
          .padding(.horizontal, DesignTokens.Spacing.sm + 4)
          .padding(.vertical, DesignTokens.Spacing.sm)
          .glassEffect(.regular, in: .capsule)

          Spacer(minLength: 0)

          Button {
            viewModel.openLinkedJuliaFullScreen()
          } label: {
            Label("Explore", systemImage: "arrow.up.left.and.arrow.down.right")
              .font(DesignTokens.Typography.caption.weight(.semibold))
              .foregroundStyle(DesignTokens.Colors.primary)
              .padding(.horizontal, DesignTokens.Spacing.md)
              .padding(.vertical, DesignTokens.Spacing.sm)
          }
          .buttonStyle(.plain)
          .glassEffect(.regular, in: .capsule)
          .help("Explore Julia full screen")

          Button {
            viewModel.setMandelbrotToJuliaActive(false)
          } label: {
            Image(systemName: "xmark")
              .font(.caption.weight(.semibold))
              .foregroundStyle(DesignTokens.Colors.textPrimary)
              .frame(width: 34, height: 34)
              .contentShape(Circle())
          }
          .buttonStyle(.plain)
          .glassEffect(.regular, in: .circle)
          .accessibilityLabel("Close Mandelbrot to Julia")
          .help("Close split view")
        }
        .padding(.horizontal, DesignTokens.Spacing.md)
        .padding(.top, DesignTokens.Spacing.sm)

        Spacer(minLength: 0)
      }
    }
    .overlay(alignment: .leading) {
      Rectangle()
        .fill(DesignTokens.Colors.border)
        .frame(width: 1)
        .ignoresSafeArea()
    }
  }
}
