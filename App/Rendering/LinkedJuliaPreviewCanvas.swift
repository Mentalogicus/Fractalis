import FractalisCore
import Metal
import MetalKit
import SwiftUI
import simd

struct LinkedJuliaSnapshot: Equatable {
  var juliaRealBig: BigFloat
  var juliaImagBig: BigFloat
  var palette: PaletteSettings
  var isCyclingPalette: Bool
}

@MainActor
final class LinkedJuliaMetalRenderer: NSObject, MTKViewDelegate {
  private static let previewIterations: UInt32 = 280

  private let device: MTLDevice
  private let commandQueue: MTLCommandQueue
  private let escapePipelineState: MTLRenderPipelineState
  private let colorPipelineState: MTLRenderPipelineState

  private var snapshot: LinkedJuliaSnapshot
  private var escapeTexture: MTLTexture?
  private var cachedRealBig: BigFloat?
  private var cachedImagBig: BigFloat?
  private var cachedWidth = 0
  private var cachedHeight = 0

  var readLivePaletteOffset: (() -> Double)?

  init?(device: MTLDevice, pixelFormat: MTLPixelFormat, initialSnapshot: LinkedJuliaSnapshot) {
    guard
      let queue = device.makeCommandQueue(),
      let library = device.makeDefaultLibrary(),
      let vertex = library.makeFunction(name: "fractalVertex"),
      let escape = library.makeFunction(name: "fractalEscapeFragment"),
      let color = library.makeFunction(name: "fractalColorFragment")
    else {
      return nil
    }

    let escapeDesc = MTLRenderPipelineDescriptor()
    escapeDesc.vertexFunction = vertex
    escapeDesc.fragmentFunction = escape
    escapeDesc.colorAttachments[0].pixelFormat = .rg32Float

    let colorDesc = MTLRenderPipelineDescriptor()
    colorDesc.vertexFunction = vertex
    colorDesc.fragmentFunction = color
    colorDesc.colorAttachments[0].pixelFormat = pixelFormat

    guard
      let escapePipeline = try? device.makeRenderPipelineState(descriptor: escapeDesc),
      let colorPipeline = try? device.makeRenderPipelineState(descriptor: colorDesc)
    else {
      return nil
    }

    self.device = device
    self.commandQueue = queue
    self.escapePipelineState = escapePipeline
    self.colorPipelineState = colorPipeline
    self.snapshot = initialSnapshot
    super.init()
  }

  func updateSnapshot(_ next: LinkedJuliaSnapshot, in view: MTKView) {
    snapshot = next
    applyDisplayMode(to: view)
  }

  func handleLayout(in view: MTKView) {
    applyDisplayMode(to: view)
  }

  func applyDisplayMode(to view: MTKView) {
    if snapshot.isCyclingPalette {
      view.enableSetNeedsDisplay = false
      view.isPaused = false
    } else {
      view.isPaused = true
      view.enableSetNeedsDisplay = true
      requestDraw(in: view)
    }
  }

  func requestDraw(in view: MTKView) {
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    #if os(iOS)
      view.setNeedsDisplay()
      view.layer.setNeedsDisplay()
    #else
      view.setNeedsDisplay(view.bounds)
    #endif
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
    applyDisplayMode(to: view)
  }

  func draw(in view: MTKView) {
    let width = Int(view.drawableSize.width)
    let height = Int(view.drawableSize.height)
    guard
      width >= 1,
      height >= 1,
      ensureEscapeTexture(width: width, height: height),
      let texture = escapeTexture,
      let renderPass = view.currentRenderPassDescriptor,
      let drawable = view.currentDrawable,
      let commandBuffer = commandQueue.makeCommandBuffer()
    else {
      return
    }

    let needsEscape =
      cachedWidth != width
      || cachedHeight != height
      || cachedRealBig != snapshot.juliaRealBig
      || cachedImagBig != snapshot.juliaImagBig

    if needsEscape {
      encodeEscapePass(into: commandBuffer, target: texture)
      cachedRealBig = snapshot.juliaRealBig
      cachedImagBig = snapshot.juliaImagBig
      cachedWidth = width
      cachedHeight = height
    }

    encodeColorPass(into: commandBuffer, renderPass: renderPass, escapeTexture: texture, width: width, height: height)
    commandBuffer.present(drawable)
    commandBuffer.commit()
  }

  private func ensureEscapeTexture(width: Int, height: Int) -> Bool {
    if let existing = escapeTexture, existing.width == width, existing.height == height {
      return true
    }
    let desc = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rg32Float,
      width: width,
      height: height,
      mipmapped: false
    )
    desc.usage = [.renderTarget, .shaderRead]
    desc.storageMode = .private
    escapeTexture = device.makeTexture(descriptor: desc)
    cachedWidth = 0
    cachedHeight = 0
    return escapeTexture != nil
  }

  private func encodeEscapePass(into commandBuffer: MTLCommandBuffer, target: MTLTexture) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store

    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    let width = Double(target.width)
    let height = Double(target.height)
    let scale = FractalMath.unitsPerPoint(viewportSize: Size2D(width: width, height: height), zoom: 1.0)
    let scalePair = DoubleFloat(scale).float32Pair
    let juliaRe = snapshot.juliaRealBig.doubleFloatValue.float32Pair
    let juliaIm = snapshot.juliaImagBig.doubleFloatValue.float32Pair

    var uniforms = EscapeShaderUniforms(
      centerRealHi: 0.0,
      centerRealLo: 0.0,
      centerImagHi: 0.0,
      centerImagLo: 0.0,
      scaleHi: scalePair.hi,
      scaleLo: scalePair.lo,
      juliaRealHi: juliaRe.hi,
      juliaRealLo: juliaRe.lo,
      juliaImagHi: juliaIm.hi,
      juliaImagLo: juliaIm.lo,
      viewportWidth: Float(width),
      viewportHeight: Float(height),
      maxIterations: Self.previewIterations,
      fractalKind: 1
    )

    encoder.setRenderPipelineState(escapePipelineState)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<EscapeShaderUniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func encodeColorPass(
    into commandBuffer: MTLCommandBuffer,
    renderPass: MTLRenderPassDescriptor,
    escapeTexture: MTLTexture,
    width: Int,
    height: Int
  ) {
    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPass) else { return }
    let palette = snapshot.palette.activePalette
    let interior = snapshot.palette.resolvedInteriorColor
    let offset =
      snapshot.isCyclingPalette ? (readLivePaletteOffset?() ?? snapshot.palette.offset) : snapshot.palette.offset

    var uniforms = ColorShaderUniforms(
      paletteOffset: Float(offset),
      paletteDensity: Float(snapshot.palette.density),
      isSmoothColoring: snapshot.palette.coloringMode == .smooth ? 1 : 0,
      hasPreviewTransform: 0,
      previewScale: 1.0,
      previewOffsetX: 0.0,
      previewOffsetY: 0.0,
      drawableWidth: Float(width),
      drawableHeight: Float(height),
      padding0: 0,
      padding1: 0,
      padding2: 0,
      stop0: Self.simdColor(palette.stop0),
      stop1: Self.simdColor(palette.stop1),
      stop2: Self.simdColor(palette.stop2),
      stop3: Self.simdColor(palette.stop3),
      stop4: Self.simdColor(palette.stop4),
      interiorColor: Self.simdColor(interior)
    )

    encoder.setRenderPipelineState(colorPipelineState)
    encoder.setFragmentTexture(escapeTexture, index: 0)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ColorShaderUniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private static func simdColor(_ color: FractalisCore.RGBColor) -> SIMD4<Float> {
    SIMD4<Float>(Float(color.r), Float(color.g), Float(color.b), 1.0)
  }
}

#if os(iOS)
  final class LinkedJuliaMTKView: MTKView {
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

  struct LinkedJuliaPreviewCanvas: UIViewRepresentable {
    let snapshot: LinkedJuliaSnapshot
    let viewModel: ExplorerViewModel

    func makeCoordinator() -> Coordinator {
      Coordinator(viewModel: viewModel)
    }

    func makeUIView(context: Context) -> LinkedJuliaMTKView {
      let view = LinkedJuliaMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
      view.isPaused = true
      view.enableSetNeedsDisplay = true
      view.autoResizeDrawable = true
      view.colorPixelFormat = .bgra8Unorm
      view.clearColor = MTLClearColor(red: 0.024, green: 0.016, blue: 0.051, alpha: 1.0)
      view.isUserInteractionEnabled = false
      context.coordinator.attach(to: view, initialSnapshot: snapshot)
      return view
    }

    func updateUIView(_ uiView: LinkedJuliaMTKView, context: Context) {
      context.coordinator.sync(snapshot, to: uiView)
    }

    static func dismantleUIView(_ uiView: LinkedJuliaMTKView, coordinator: Coordinator) {
      coordinator.detach(from: uiView)
    }

    @MainActor
    final class Coordinator {
      private let viewModel: ExplorerViewModel
      private var renderer: LinkedJuliaMetalRenderer?

      init(viewModel: ExplorerViewModel) {
        self.viewModel = viewModel
      }

      func attach(to view: LinkedJuliaMTKView, initialSnapshot: LinkedJuliaSnapshot) {
        guard let device = view.device else { return }
        let metalRenderer = LinkedJuliaMetalRenderer(
          device: device,
          pixelFormat: view.colorPixelFormat,
          initialSnapshot: initialSnapshot
        )
        metalRenderer?.readLivePaletteOffset = { [weak viewModel] in
          viewModel?.livePaletteOffset ?? 0.0
        }
        renderer = metalRenderer
        view.delegate = metalRenderer
        view.onLayout = { [weak metalRenderer] mtkView in
          metalRenderer?.handleLayout(in: mtkView)
        }
        metalRenderer?.applyDisplayMode(to: view)
      }

      func sync(_ snapshot: LinkedJuliaSnapshot, to view: LinkedJuliaMTKView) {
        renderer?.updateSnapshot(snapshot, in: view)
      }

      func detach(from view: LinkedJuliaMTKView) {
        view.isPaused = true
        view.delegate = nil
        view.onLayout = nil
        renderer = nil
      }
    }
  }
#else
  final class LinkedJuliaMTKView: MTKView {
    var onLayout: ((MTKView) -> Void)?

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
  }

  struct LinkedJuliaPreviewCanvas: NSViewRepresentable {
    let snapshot: LinkedJuliaSnapshot
    let viewModel: ExplorerViewModel

    func makeCoordinator() -> Coordinator {
      Coordinator(viewModel: viewModel)
    }

    func makeNSView(context: Context) -> LinkedJuliaMTKView {
      let view = LinkedJuliaMTKView(frame: .zero, device: MTLCreateSystemDefaultDevice())
      view.isPaused = true
      view.enableSetNeedsDisplay = true
      view.autoResizeDrawable = true
      view.colorPixelFormat = .bgra8Unorm
      view.clearColor = MTLClearColor(red: 0.024, green: 0.016, blue: 0.051, alpha: 1.0)
      context.coordinator.attach(to: view, initialSnapshot: snapshot)
      return view
    }

    func updateNSView(_ nsView: LinkedJuliaMTKView, context: Context) {
      context.coordinator.sync(snapshot, to: nsView)
    }

    static func dismantleNSView(_ nsView: LinkedJuliaMTKView, coordinator: Coordinator) {
      coordinator.detach(from: nsView)
    }

    @MainActor
    final class Coordinator {
      private let viewModel: ExplorerViewModel
      private var renderer: LinkedJuliaMetalRenderer?

      init(viewModel: ExplorerViewModel) {
        self.viewModel = viewModel
      }

      func attach(to view: LinkedJuliaMTKView, initialSnapshot: LinkedJuliaSnapshot) {
        guard let device = view.device else { return }
        let metalRenderer = LinkedJuliaMetalRenderer(
          device: device,
          pixelFormat: view.colorPixelFormat,
          initialSnapshot: initialSnapshot
        )
        metalRenderer?.readLivePaletteOffset = { [weak viewModel] in
          viewModel?.livePaletteOffset ?? 0.0
        }
        renderer = metalRenderer
        view.delegate = metalRenderer
        view.onLayout = { [weak metalRenderer] mtkView in
          metalRenderer?.handleLayout(in: mtkView)
        }
        metalRenderer?.applyDisplayMode(to: view)
      }

      func sync(_ snapshot: LinkedJuliaSnapshot, to view: LinkedJuliaMTKView) {
        renderer?.updateSnapshot(snapshot, in: view)
      }

      func detach(from view: LinkedJuliaMTKView) {
        view.isPaused = true
        view.delegate = nil
        view.onLayout = nil
        renderer = nil
      }
    }
  }
#endif
