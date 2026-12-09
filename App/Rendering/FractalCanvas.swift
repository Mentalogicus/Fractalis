import FractalisCore
import MetalKit
import SwiftUI

#if os(iOS)
  import UIKit

  final class InteractiveFractalMTKView: MTKView {
    var onLayout: ((MTKView) -> Void)?

    override func layoutSubviews() {
      super.layoutSubviews()
      onLayout?(self)
    }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window != nil {
        onLayout?(self)
      }
    }
  }

  struct FractalCanvas: UIViewRepresentable {
    let snapshot: RenderSnapshot
    let viewModel: ExplorerViewModel

    func makeCoordinator() -> Coordinator {
      Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> InteractiveFractalMTKView {
      let view = InteractiveFractalMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
      view.isPaused = true
      view.enableSetNeedsDisplay = true
      view.autoResizeDrawable = false
      view.colorPixelFormat = .bgra8Unorm
      view.clearColor = MTLClearColor(red: 0.024, green: 0.016, blue: 0.051, alpha: 1.0)
      view.isMultipleTouchEnabled = true

      context.coordinator.attach(to: view, initialSnapshot: snapshot)
      return view
    }

    func updateUIView(_ uiView: InteractiveFractalMTKView, context: Context) {
      context.coordinator.sync(snapshot, to: uiView)
    }

    static func dismantleUIView(_ uiView: InteractiveFractalMTKView, coordinator: Coordinator) {
      coordinator.detach(from: uiView)
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
      private let viewModel: ExplorerViewModel
      private var renderer: FractalMetalRenderer?
      private var lastPinchScale: CGFloat = 1.0
      private var lastPanTranslation: CGPoint = .zero

      init(viewModel: ExplorerViewModel) {
        self.viewModel = viewModel
      }

      func attach(to view: InteractiveFractalMTKView, initialSnapshot: RenderSnapshot) {
        guard let device = view.device,
          let metalRenderer = FractalMetalRenderer(
            device: device,
            pixelFormat: view.colorPixelFormat,
            initialSnapshot: initialSnapshot
          )
        else {
          viewModel.markMetalUnavailable()
          return
        }

        metalRenderer.onSharpeningChanged = { [weak viewModel] sharpening in
          viewModel?.setSharpening(sharpening)
        }
        metalRenderer.onDeepProgressChanged = { [weak viewModel] progress in
          viewModel?.setDeepRenderProgress(progress)
        }
        metalRenderer.onViewportSizeChanged = { [weak viewModel] size in
          Task { @MainActor [weak viewModel] in
            viewModel?.updateViewportSize(size)
          }
        }
        metalRenderer.onAdvancePaletteCycle = { [weak viewModel] dt in
          viewModel?.advancePaletteCycle(deltaTime: dt) ?? 0.0
        }
        metalRenderer.onChaosPointsChanged = { [weak viewModel] points in
          viewModel?.setRenderedChaosPoints(points)
        }
        renderer = metalRenderer
        view.delegate = metalRenderer
        view.onLayout = { [weak metalRenderer] mtkView in
          metalRenderer?.handleLayout(in: mtkView)
        }

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.maximumNumberOfTouches = 2
        pan.delegate = self
        view.addGestureRecognizer(pan)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        pinch.delegate = self
        view.addGestureRecognizer(pinch)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        view.addGestureRecognizer(doubleTap)

        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTap.numberOfTapsRequired = 1
        singleTap.require(toFail: doubleTap)
        view.addGestureRecognizer(singleTap)
      }

      func sync(_ snapshot: RenderSnapshot, to view: InteractiveFractalMTKView) {
        renderer?.updateSnapshot(snapshot, in: view)
      }

      func detach(from view: InteractiveFractalMTKView) {
        view.isPaused = true
        view.delegate = nil
        view.onLayout = nil
        renderer = nil
      }

      func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
      ) -> Bool {
        true
      }

      @objc private func handlePan(_ recognizer: UIPanGestureRecognizer) {
        guard let view = recognizer.view else { return }
        let size = Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height))
        let translation = recognizer.translation(in: view)

        switch recognizer.state {
        case .began:
          lastPanTranslation = .zero
          viewModel.beginInteractiveGesture()
        case .changed:
          let dx = Double(translation.x - lastPanTranslation.x)
          let dy = Double(translation.y - lastPanTranslation.y)
          lastPanTranslation = translation
          viewModel.incrementalPan(deltaX: dx, deltaY: dy, viewportSize: size)
        case .ended, .cancelled, .failed:
          lastPanTranslation = .zero
          viewModel.endInteractiveGesture()
        default:
          break
        }
      }

      @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        guard let view = recognizer.view else { return }
        let size = Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height))
        let location = recognizer.location(in: view)
        let anchor = Point2D(x: Double(location.x), y: Double(location.y))

        switch recognizer.state {
        case .began:
          lastPinchScale = 1.0
          viewModel.beginInteractiveGesture()
        case .changed:
          let deltaFactor = Double(recognizer.scale / max(lastPinchScale, 0.001))
          lastPinchScale = recognizer.scale
          viewModel.interactiveZoom(factor: deltaFactor, anchor: anchor, viewportSize: size)
        case .ended, .cancelled, .failed:
          lastPinchScale = 1.0
          viewModel.endInteractiveGesture()
        default:
          break
        }
      }

      @objc private func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
        guard let view = recognizer.view else { return }
        let loc = recognizer.location(in: view)
        let size = Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height))
        viewModel.animatedDoubleTapZoom(
          at: Point2D(x: Double(loc.x), y: Double(loc.y)),
          viewportSize: size
        )
      }

      @objc private func handleSingleTap(_ recognizer: UITapGestureRecognizer) {
        guard let view = recognizer.view else {
          viewModel.togglePureCanvas()
          return
        }
        let loc = recognizer.location(in: view)
        let size = Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height))
        viewModel.handleCanvasSingleTap(
          at: Point2D(x: Double(loc.x), y: Double(loc.y)),
          viewportSize: size
        )
      }
    }
  }
#else
  import AppKit

  final class InteractiveFractalMTKView: MTKView {
    var onPanBegan: (() -> Void)?
    var onPanDelta: ((Double, Double, Size2D) -> Void)?
    var onPanEnded: (() -> Void)?
    var onZoom: ((Double, Point2D, Size2D) -> Void)?
    var onZoomEnded: (() -> Void)?
    var onDoubleClick: ((Point2D, Size2D) -> Void)?
    var onSingleClick: ((Point2D, Size2D) -> Void)?
    var onLayout: ((MTKView) -> Void)?

    private var dragOrigin: NSPoint?
    private var lastDragLocation: NSPoint?
    private var didMoveDuringDrag = false
    private var wheelEndTask: Task<Void, Never>?

    override var acceptsFirstResponder: Bool { true }

    override func layout() {
      super.layout()
      onLayout?(self)
    }

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if window != nil {
        onLayout?(self)
      }
    }

    private func topLeftPoint(from event: NSEvent) -> Point2D {
      let local = convert(event.locationInWindow, from: nil)
      return Point2D(x: Double(local.x), y: Double(bounds.height - local.y))
    }

    private var currentSize: Size2D {
      Size2D(width: Double(bounds.width), height: Double(bounds.height))
    }

    override func mouseDown(with event: NSEvent) {
      if event.clickCount == 2 {
        dragOrigin = nil
        lastDragLocation = nil
        didMoveDuringDrag = false
        onDoubleClick?(topLeftPoint(from: event), currentSize)
        return
      }
      let local = convert(event.locationInWindow, from: nil)
      dragOrigin = local
      lastDragLocation = local
      didMoveDuringDrag = false
      onPanBegan?()
    }

    override func mouseDragged(with event: NSEvent) {
      let local = convert(event.locationInWindow, from: nil)
      if let origin = dragOrigin, hypot(local.x - origin.x, local.y - origin.y) > 4.0 {
        didMoveDuringDrag = true
      }
      if let previous = lastDragLocation {
        let dx = Double(local.x - previous.x)
        // AppKit y increases upward; FractalMath expects screen-downward dy
        let dy = Double(previous.y - local.y)
        onPanDelta?(dx, dy, currentSize)
      }
      lastDragLocation = local
    }

    override func mouseUp(with event: NSEvent) {
      let wasClick = dragOrigin != nil && !didMoveDuringDrag && event.clickCount == 1
      dragOrigin = nil
      didMoveDuringDrag = false
      if lastDragLocation != nil {
        lastDragLocation = nil
        onPanEnded?()
      }
      if wasClick {
        onSingleClick?(topLeftPoint(from: event), currentSize)
      }
    }

    override func scrollWheel(with event: NSEvent) {
      let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY * 0.01 : event.scrollingDeltaY * 0.12
      guard abs(delta) > 0.0001 else { return }
      let factor = exp(Double(delta))
      onZoom?(factor, topLeftPoint(from: event), currentSize)

      wheelEndTask?.cancel()
      wheelEndTask = Task { @MainActor [weak self] in
        try? await Task.sleep(for: .milliseconds(220))
        guard !Task.isCancelled else { return }
        self?.onZoomEnded?()
      }
    }

    override func magnify(with event: NSEvent) {
      let factor = max(0.2, 1.0 + Double(event.magnification))
      onZoom?(factor, topLeftPoint(from: event), currentSize)
      if event.phase == .ended || event.phase == .cancelled {
        onZoomEnded?()
      }
    }
  }

  struct FractalCanvas: NSViewRepresentable {
    let snapshot: RenderSnapshot
    let viewModel: ExplorerViewModel

    func makeCoordinator() -> Coordinator {
      Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> InteractiveFractalMTKView {
      let view = InteractiveFractalMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
      view.isPaused = true
      view.enableSetNeedsDisplay = true
      view.autoResizeDrawable = false
      view.colorPixelFormat = .bgra8Unorm
      view.clearColor = MTLClearColor(red: 0.024, green: 0.016, blue: 0.051, alpha: 1.0)

      context.coordinator.attach(to: view, initialSnapshot: snapshot)
      return view
    }

    func updateNSView(_ nsView: InteractiveFractalMTKView, context: Context) {
      context.coordinator.sync(snapshot, to: nsView)
    }

    static func dismantleNSView(_ nsView: InteractiveFractalMTKView, coordinator: Coordinator) {
      coordinator.detach(from: nsView)
    }

    @MainActor
    final class Coordinator {
      private let viewModel: ExplorerViewModel
      private var renderer: FractalMetalRenderer?

      init(viewModel: ExplorerViewModel) {
        self.viewModel = viewModel
      }

      func attach(to view: InteractiveFractalMTKView, initialSnapshot: RenderSnapshot) {
        guard let device = view.device,
          let metalRenderer = FractalMetalRenderer(
            device: device,
            pixelFormat: view.colorPixelFormat,
            initialSnapshot: initialSnapshot
          )
        else {
          viewModel.markMetalUnavailable()
          return
        }

        metalRenderer.onSharpeningChanged = { [weak viewModel] sharpening in
          viewModel?.setSharpening(sharpening)
        }
        metalRenderer.onDeepProgressChanged = { [weak viewModel] progress in
          viewModel?.setDeepRenderProgress(progress)
        }
        metalRenderer.onViewportSizeChanged = { [weak viewModel] size in
          Task { @MainActor [weak viewModel] in
            viewModel?.updateViewportSize(size)
          }
        }
        metalRenderer.onAdvancePaletteCycle = { [weak viewModel] dt in
          viewModel?.advancePaletteCycle(deltaTime: dt) ?? 0.0
        }
        metalRenderer.onChaosPointsChanged = { [weak viewModel] points in
          viewModel?.setRenderedChaosPoints(points)
        }
        renderer = metalRenderer
        view.delegate = metalRenderer
        view.onLayout = { [weak metalRenderer] mtkView in
          metalRenderer?.handleLayout(in: mtkView)
        }

        view.onPanBegan = { [weak viewModel] in
          viewModel?.beginInteractiveGesture()
        }
        view.onPanDelta = { [weak viewModel] dx, dy, size in
          viewModel?.incrementalPan(deltaX: dx, deltaY: dy, viewportSize: size)
        }
        view.onPanEnded = { [weak viewModel] in
          viewModel?.endInteractiveGesture()
        }
        view.onZoom = { [weak viewModel] factor, anchor, size in
          viewModel?.interactiveZoom(factor: factor, anchor: anchor, viewportSize: size)
        }
        view.onZoomEnded = { [weak viewModel] in
          viewModel?.endInteractiveGesture()
        }
        view.onDoubleClick = { [weak viewModel] anchor, size in
          viewModel?.animatedDoubleTapZoom(at: anchor, viewportSize: size)
        }
        view.onSingleClick = { [weak viewModel] point, size in
          guard let viewModel, viewModel.state.isMandelbrotToJuliaActive else { return }
          viewModel.handleCanvasSingleTap(at: point, viewportSize: size)
        }
      }

      func sync(_ snapshot: RenderSnapshot, to view: InteractiveFractalMTKView) {
        renderer?.updateSnapshot(snapshot, in: view)
      }

      func detach(from view: InteractiveFractalMTKView) {
        view.isPaused = true
        view.delegate = nil
        view.onLayout = nil
        renderer = nil
      }
    }
  }
#endif
