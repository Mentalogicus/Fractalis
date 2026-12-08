import FractalisCore
import SwiftUI

private struct FrameQuadShape: Shape {
  let points: [CGPoint]

  func path(in rect: CGRect) -> Path {
    var path = Path()
    guard let first = points.first else { return path }
    path.move(to: first)
    for point in points.dropFirst() {
      path.addLine(to: point)
    }
    path.closeSubpath()
    return path
  }
}

private struct FrameGeometry {
  let corners: [CGPoint]
  let center: CGPoint
  let topMid: CGPoint
  let topRight: CGPoint
  let bottomRight: CGPoint
  let rotateHandle: CGPoint
}

struct ChaosCopyFramesOverlay: View {
  let viewModel: ExplorerViewModel

  @State private var dragStartTransform: AffineTransform2D?
  @State private var draggingRuleIndex: Int?

  private static let canvasSpaceName = "chaosFramesCanvas"

  private var chaos: ChaosSettings { viewModel.state.chaos }
  private var preset: ChaosPreset { chaos.activePreset }
  private var viewport: ViewportState { viewModel.state.chaosView }

  var body: some View {
    GeometryReader { proxy in
      let canvasSize = Size2D(width: Double(proxy.size.width), height: Double(proxy.size.height))
      let refCorners = referenceFrameCorners(in: canvasSize)
      let selectedIdx = chaos.selectedTransformIndex
      let indexedTransforms = Array(chaos.transforms.enumerated())
      let nonSelected = indexedTransforms.filter { $0.offset != selectedIdx }

      ZStack {
        referenceFrameView(corners: refCorners)

        // Render non-selected frames first so the selected frame and its handles always sit on top.
        ForEach(nonSelected, id: \.element.id) { item in
          let geom = frameGeometry(for: item.element, in: canvasSize)
          copyFrameView(index: item.offset, geom: geom, isSelected: false, canvasSize: canvasSize)
        }

        if chaos.transforms.indices.contains(selectedIdx) {
          let selectedGeom = frameGeometry(for: chaos.transforms[selectedIdx], in: canvasSize)
          copyFrameView(index: selectedIdx, geom: selectedGeom, isSelected: true, canvasSize: canvasSize)
          selectedHandlesOverlay(index: selectedIdx, geom: selectedGeom, canvasSize: canvasSize)
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
      .coordinateSpace(name: Self.canvasSpaceName)
    }
  }

  private func referenceFrameView(corners: [CGPoint]) -> some View {
    FrameQuadShape(points: corners)
      .stroke(
        Color.white.opacity(0.28),
        style: StrokeStyle(lineWidth: 1.25, dash: [6, 5])
      )
      .allowsHitTesting(false)
  }

  private func copyFrameView(
    index: Int,
    geom: FrameGeometry,
    isSelected: Bool,
    canvasSize: Size2D
  ) -> some View {
    let color = ChaosRuleColors.color(for: index)
    return ZStack {
      FrameQuadShape(points: geom.corners)
        .fill(color.opacity(isSelected ? 0.16 : 0.07))

      FrameQuadShape(points: geom.corners)
        .stroke(color.opacity(isSelected ? 0.98 : 0.62), lineWidth: isSelected ? 2.2 : 1.3)

      Text("f\(index + 1)")
        .font(DesignTokens.Typography.numeric.weight(.bold))
        .foregroundStyle(color)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(
          Capsule(style: .continuous)
            .fill(DesignTokens.Colors.background.opacity(isSelected ? 0.85 : 0.65))
        )
        .position(geom.center)
        .allowsHitTesting(false)
    }
    .contentShape(FrameQuadShape(points: geom.corners))
    .onTapGesture {
      viewModel.selectChaosTransform(at: index, pulseHighlight: true)
    }
    .gesture(moveFrameGesture(index: index, canvasSize: canvasSize))
  }

  private func selectedHandlesOverlay(
    index: Int,
    geom: FrameGeometry,
    canvasSize: Size2D
  ) -> some View {
    let color = ChaosRuleColors.color(for: index)
    return ZStack {
      Path { path in
        path.move(to: geom.topRight)
        path.addLine(to: geom.rotateHandle)
      }
      .stroke(color.opacity(0.9), lineWidth: 1.6)
      .allowsHitTesting(false)

      // Bottom-right ● Resize handle (44 × 44 pt hit target)
      handleTarget(at: geom.bottomRight, label: "Resize frame f\(index + 1)") {
        Circle()
          .fill(color)
          .overlay(Circle().stroke(DesignTokens.Colors.background, lineWidth: 2))
          .frame(width: 14, height: 14)
      }
      .gesture(resizeHandleGesture(index: index, canvasSize: canvasSize))

      // Top-edge ◆ Shear handle (44 × 44 pt hit target)
      handleTarget(at: geom.topMid, label: "Shear frame f\(index + 1)") {
        Rectangle()
          .fill(ChaosRuleColors.shearHandleAccent)
          .overlay(Rectangle().stroke(DesignTokens.Colors.background, lineWidth: 1.8))
          .frame(width: 12, height: 12)
          .rotationEffect(.degrees(45))
      }
      .gesture(shearHandleGesture(index: index, canvasSize: canvasSize))

      // Top-right stem ○ Rotate handle (44 × 44 pt hit target)
      handleTarget(at: geom.rotateHandle, label: "Rotate frame f\(index + 1)") {
        Circle()
          .fill(DesignTokens.Colors.background)
          .overlay(Circle().stroke(color, lineWidth: 2.2))
          .frame(width: 14, height: 14)
      }
      .gesture(rotateHandleGesture(index: index, canvasSize: canvasSize))
    }
  }

  private func handleTarget<Content: View>(
    at position: CGPoint,
    label: String,
    @ViewBuilder visual: () -> Content
  ) -> some View {
    ZStack {
      Color.clear
        .frame(width: 44, height: 44)
      visual()
    }
    .contentShape(Rectangle())
    .position(position)
    .accessibilityLabel(label)
  }

  private func moveFrameGesture(index: Int, canvasSize: Size2D) -> some Gesture {
    DragGesture(minimumDistance: 2, coordinateSpace: .named(Self.canvasSpaceName))
      .onChanged { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let wStart = screenToWorld(value.startLocation, in: canvasSize)
        let wNow = screenToWorld(value.location, in: canvasSize)
        let updated = start.shifted(dx: wNow.x - wStart.x, dy: wNow.y - wStart.y)
        viewModel.updateChaosTransform(at: index, transform: updated, isEditing: true)
      }
      .onEnded { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let wStart = screenToWorld(value.startLocation, in: canvasSize)
        let wNow = screenToWorld(value.location, in: canvasSize)
        let updated = start.shifted(dx: wNow.x - wStart.x, dy: wNow.y - wStart.y)
        endDrag(index: index, finalTransform: updated)
      }
  }

  private func resizeHandleGesture(index: Int, canvasSize: Size2D) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.canvasSpaceName))
      .onChanged { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let updated = computeResized(
          start: start, startScreen: value.startLocation, nowScreen: value.location, in: canvasSize)
        viewModel.updateChaosTransform(at: index, transform: updated, isEditing: true)
      }
      .onEnded { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let updated = computeResized(
          start: start, startScreen: value.startLocation, nowScreen: value.location, in: canvasSize)
        endDrag(index: index, finalTransform: updated)
      }
  }

  private func shearHandleGesture(index: Int, canvasSize: Size2D) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.canvasSpaceName))
      .onChanged { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let updated = computeSheared(
          start: start, startScreen: value.startLocation, nowScreen: value.location, in: canvasSize)
        viewModel.updateChaosTransform(at: index, transform: updated, isEditing: true)
      }
      .onEnded { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let updated = computeSheared(
          start: start, startScreen: value.startLocation, nowScreen: value.location, in: canvasSize)
        endDrag(index: index, finalTransform: updated)
      }
  }

  private func rotateHandleGesture(index: Int, canvasSize: Size2D) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.canvasSpaceName))
      .onChanged { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let updated = computeRotated(
          start: start, startScreen: value.startLocation, nowScreen: value.location, in: canvasSize)
        viewModel.updateChaosTransform(at: index, transform: updated, isEditing: true)
      }
      .onEnded { value in
        guard let start = beginDragIfNeeded(index: index) else { return }
        let updated = computeRotated(
          start: start, startScreen: value.startLocation, nowScreen: value.location, in: canvasSize)
        endDrag(index: index, finalTransform: updated)
      }
  }

  private func beginDragIfNeeded(index: Int) -> AffineTransform2D? {
    guard chaos.transforms.indices.contains(index) else { return nil }
    if draggingRuleIndex == index, let existing = dragStartTransform {
      return existing
    }
    if chaos.selectedTransformIndex != index {
      viewModel.selectChaosTransform(at: index, pulseHighlight: false)
    }
    let current = chaos.transforms[index]
    draggingRuleIndex = index
    dragStartTransform = current
    return current
  }

  private func endDrag(index: Int, finalTransform: AffineTransform2D) {
    draggingRuleIndex = nil
    dragStartTransform = nil
    viewModel.updateChaosTransform(at: index, transform: finalTransform, isEditing: false)
  }

  private func computeResized(
    start: AffineTransform2D,
    startScreen: CGPoint,
    nowScreen: CGPoint,
    in canvasSize: Size2D
  ) -> AffineTransform2D {
    let center = start.mapPoint(preset.refCenter)
    let wStart = screenToWorld(startScreen, in: canvasSize)
    let wNow = screenToWorld(nowScreen, in: canvasSize)
    let startDist = max(0.05, hypot(wStart.x - center.x, wStart.y - center.y))
    let nowDist = max(0.02, hypot(wNow.x - center.x, wNow.y - center.y))
    return start.scaled(by: nowDist / startDist, refCenter: preset.refCenter)
  }

  private func computeSheared(
    start: AffineTransform2D,
    startScreen: CGPoint,
    nowScreen: CGPoint,
    in canvasSize: Size2D
  ) -> AffineTransform2D {
    let ref = preset.refCenter
    let half = preset.refHalfSize
    let topLeft = start.mapPoint(Point2D(x: ref.x - half, y: ref.y + half))
    let topRight = start.mapPoint(Point2D(x: ref.x + half, y: ref.y + half))
    let topMid = start.mapPoint(Point2D(x: ref.x, y: ref.y + half))
    let center = start.mapPoint(ref)

    let edgeX = topRight.x - topLeft.x
    let edgeY = topRight.y - topLeft.y
    let edgeLen = max(0.05, hypot(edgeX, edgeY))
    let dirX = edgeX / edgeLen
    let dirY = edgeY / edgeLen
    let halfHeight = max(0.08, hypot(topMid.x - center.x, topMid.y - center.y))

    let wStart = screenToWorld(startScreen, in: canvasSize)
    let wNow = screenToWorld(nowScreen, in: canvasSize)
    let deltaAlong = (wNow.x - wStart.x) * dirX + (wNow.y - wStart.y) * dirY
    let targetShear = start.decomposedGeometry.shear + deltaAlong / halfHeight
    return start.sheared(to: targetShear, refCenter: ref)
  }

  private func computeRotated(
    start: AffineTransform2D,
    startScreen: CGPoint,
    nowScreen: CGPoint,
    in canvasSize: Size2D
  ) -> AffineTransform2D {
    let center = start.mapPoint(preset.refCenter)
    let wStart = screenToWorld(startScreen, in: canvasSize)
    let wNow = screenToWorld(nowScreen, in: canvasSize)
    let a0 = atan2(wStart.y - center.y, wStart.x - center.x)
    let a1 = atan2(wNow.y - center.y, wNow.x - center.x)
    return start.rotated(by: a1 - a0, refCenter: preset.refCenter)
  }

  private func referenceFrameCorners(in canvasSize: Size2D) -> [CGPoint] {
    let ref = preset.refCenter
    let half = preset.refHalfSize
    let worldCorners = [
      Point2D(x: ref.x - half, y: ref.y + half),
      Point2D(x: ref.x + half, y: ref.y + half),
      Point2D(x: ref.x + half, y: ref.y - half),
      Point2D(x: ref.x - half, y: ref.y - half),
    ]
    return worldCorners.map { worldToScreen($0, in: canvasSize) }
  }

  private func frameGeometry(for rule: AffineTransform2D, in canvasSize: Size2D) -> FrameGeometry {
    let ref = preset.refCenter
    let half = preset.refHalfSize
    let worldCorners = [
      Point2D(x: ref.x - half, y: ref.y + half),
      Point2D(x: ref.x + half, y: ref.y + half),
      Point2D(x: ref.x + half, y: ref.y - half),
      Point2D(x: ref.x - half, y: ref.y - half),
    ]
    let corners = worldCorners.map { worldToScreen(rule.mapPoint($0), in: canvasSize) }
    let center = worldToScreen(rule.mapPoint(ref), in: canvasSize)
    let topMid = CGPoint(x: (corners[0].x + corners[1].x) * 0.5, y: (corners[0].y + corners[1].y) * 0.5)
    let topRight = corners[1]
    let bottomRight = corners[2]

    let dx = topRight.x - center.x
    let dy = topRight.y - center.y
    let dist = max(1.0, hypot(dx, dy))
    let stemLength: CGFloat = 24.0
    let rotateHandle = CGPoint(
      x: topRight.x + (dx / dist) * stemLength,
      y: topRight.y + (dy / dist) * stemLength
    )

    return FrameGeometry(
      corners: corners,
      center: center,
      topMid: topMid,
      topRight: topRight,
      bottomRight: bottomRight,
      rotateHandle: rotateHandle
    )
  }

  private func worldToScreen(_ point: Point2D, in canvasSize: Size2D) -> CGPoint {
    let screen = FractalMath.chaosWorldToScreen(
      worldPoint: point,
      preset: preset,
      viewport: viewport,
      viewportSize: canvasSize
    )
    return CGPoint(x: screen.x, y: screen.y)
  }

  private func screenToWorld(_ point: CGPoint, in canvasSize: Size2D) -> Point2D {
    FractalMath.chaosScreenToWorld(
      screenPoint: Point2D(x: Double(point.x), y: Double(point.y)),
      preset: preset,
      viewport: viewport,
      viewportSize: canvasSize
    )
  }
}
