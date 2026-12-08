import FractalisCore
import Metal
import MetalKit
import QuartzCore
import simd

/// Uniform layout mirroring `EscapeUniforms` in `FractalShaders.metal`.
struct EscapeShaderUniforms {
  var centerRealHi: Float
  var centerRealLo: Float
  var centerImagHi: Float
  var centerImagLo: Float
  var scaleHi: Float
  var scaleLo: Float
  var juliaRealHi: Float
  var juliaRealLo: Float
  var juliaImagHi: Float
  var juliaImagLo: Float
  var viewportWidth: Float
  var viewportHeight: Float
  var maxIterations: UInt32
  var fractalKind: UInt32
}

/// Uniform layout mirroring `ColorUniforms` in `FractalShaders.metal`.
struct ColorShaderUniforms {
  var paletteOffset: Float
  var paletteDensity: Float
  var isSmoothColoring: UInt32
  var padding0: UInt32
  var stop0: SIMD4<Float>
  var stop1: SIMD4<Float>
  var stop2: SIMD4<Float>
  var stop3: SIMD4<Float>
  var stop4: SIMD4<Float>
  var interiorColor: SIMD4<Float>
}

struct RenderSnapshot: Equatable {
  var fractal: FractalKind
  var viewport: ViewportState
  var maxIterations: Int
  var juliaReal: Double
  var juliaImag: Double
  var palette: PaletteSettings
  var isCyclingPalette: Bool
  var isInteracting: Bool
}

private struct EscapeCacheKey: Equatable {
  var fractal: FractalKind
  var viewport: ViewportState
  var maxIterations: Int
  var juliaReal: Double
  var juliaImag: Double
  var width: Int
  var height: Int
}

@MainActor
final class FractalMetalRenderer: NSObject, MTKViewDelegate {
  private let device: MTLDevice
  private let commandQueue: MTLCommandQueue
  private let escapePipelineState: MTLRenderPipelineState
  private let colorPipelineState: MTLRenderPipelineState

  var snapshot: RenderSnapshot
  var onSharpeningChanged: ((Bool) -> Void)?
  var onViewportSizeChanged: ((Size2D) -> Void)?
  var onAdvancePaletteCycle: ((Double) -> Double)?

  private var escapeFieldTexture: MTLTexture?
  private var cachedEscapeKey: EscapeCacheKey?
  private var lastFrameDurationMs: Double = 0
  private var isUsingHalfResolution = false
  private var sharpeningIndicatorVisible = false
  private var sharpeningDelayTask: Task<Void, Never>?
  private var lastCycleTimestamp: CFTimeInterval?

  init?(
    device: MTLDevice,
    pixelFormat: MTLPixelFormat,
    initialSnapshot: RenderSnapshot
  ) {
    guard
      let queue = device.makeCommandQueue(),
      let library = device.makeDefaultLibrary(),
      let vertexFunction = library.makeFunction(name: "fractalVertex"),
      let escapeFunction = library.makeFunction(name: "fractalEscapeFragment"),
      let colorFunction = library.makeFunction(name: "fractalColorFragment")
    else {
      return nil
    }

    let escapeDescriptor = MTLRenderPipelineDescriptor()
    escapeDescriptor.vertexFunction = vertexFunction
    escapeDescriptor.fragmentFunction = escapeFunction
    escapeDescriptor.colorAttachments[0].pixelFormat = .rg32Float

    let colorDescriptor = MTLRenderPipelineDescriptor()
    colorDescriptor.vertexFunction = vertexFunction
    colorDescriptor.fragmentFunction = colorFunction
    colorDescriptor.colorAttachments[0].pixelFormat = pixelFormat

    guard
      let escapePipeline = try? device.makeRenderPipelineState(descriptor: escapeDescriptor),
      let colorPipeline = try? device.makeRenderPipelineState(descriptor: colorDescriptor)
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

  func updateSnapshot(_ next: RenderSnapshot, in view: MTKView) {
    let wasInteracting = snapshot.isInteracting
    let wasCycling = snapshot.isCyclingPalette
    snapshot = next

    // Render at 0.5x during active motion if the previous escape pass exceeded 16 ms;
    // immediately restore full native Retina resolution when motion settles.
    let shouldDropResolution = next.isInteracting && lastFrameDurationMs > 16.0
    if shouldDropResolution != isUsingHalfResolution || (wasInteracting && !next.isInteracting) {
      isUsingHalfResolution = shouldDropResolution
    }

    applyResolutionScale(to: view)

    if next.isCyclingPalette != wasCycling {
      if next.isCyclingPalette {
        lastCycleTimestamp = CACurrentMediaTime()
        view.enableSetNeedsDisplay = false
        view.isPaused = false
      } else {
        lastCycleTimestamp = nil
        view.isPaused = true
        view.enableSetNeedsDisplay = true
        requestDraw(in: view)
      }
    } else if !next.isCyclingPalette {
      requestDraw(in: view)
    }
  }

  func handleLayout(in view: MTKView) {
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    onViewportSizeChanged?(Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height)))
    applyResolutionScale(to: view)
    if !snapshot.isCyclingPalette {
      requestDraw(in: view)
    }
  }

  func applyResolutionScale(to view: MTKView) {
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    let factor: CGFloat = isUsingHalfResolution ? 0.5 : 1.0
    #if os(iOS)
      let rawScale = view.traitCollection.displayScale
      let nativeScale = rawScale > 0 ? rawScale : 3.0
    #else
      let nativeScale = view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0
    #endif
    let width = max(1, (view.bounds.width * nativeScale * factor).rounded())
    let height = max(1, (view.bounds.height * nativeScale * factor).rounded())
    let targetSize = CGSize(width: width, height: height)
    if view.drawableSize != targetSize {
      view.drawableSize = targetSize
    }
  }

  func requestDraw(in view: MTKView) {
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    #if os(iOS)
      view.setNeedsDisplay()
    #else
      view.setNeedsDisplay(view.bounds)
    #endif
  }

  func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    onViewportSizeChanged?(Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height)))
    if !snapshot.isCyclingPalette {
      requestDraw(in: view)
    }
  }

  func draw(in view: MTKView) {
    let texW = Int(view.drawableSize.width)
    let texH = Int(view.drawableSize.height)
    guard
      view.bounds.width > 0,
      view.bounds.height > 0,
      texW >= 1,
      texH >= 1,
      let escapeTexture = ensureEscapeTexture(width: texW, height: texH),
      let renderPass = view.currentRenderPassDescriptor,
      let drawable = view.currentDrawable,
      let commandBuffer = commandQueue.makeCommandBuffer()
    else {
      return
    }

    if snapshot.isCyclingPalette {
      let now = CACurrentMediaTime()
      let dt = lastCycleTimestamp.map { max(0.0, now - $0) } ?? 0.0
      lastCycleTimestamp = now
      if dt > 0, let updatedOffset = onAdvancePaletteCycle?(dt) {
        snapshot.palette.offset = updatedOffset
      }
    }

    let currentKey = EscapeCacheKey(
      fractal: snapshot.fractal,
      viewport: snapshot.viewport,
      maxIterations: snapshot.maxIterations,
      juliaReal: snapshot.juliaReal,
      juliaImag: snapshot.juliaImag,
      width: texW,
      height: texH
    )

    let needsEscapePass = cachedEscapeKey != currentKey
    if needsEscapePass {
      encodeEscapePass(
        into: commandBuffer,
        target: escapeTexture,
        width: Double(texW),
        height: Double(texH)
      )
      cachedEscapeKey = currentKey
    }

    encodeColorPass(into: commandBuffer, renderPass: renderPass, escapeTexture: escapeTexture)

    if needsEscapePass {
      let startTime = CACurrentMediaTime()
      scheduleSharpeningIndicator()
      commandBuffer.addCompletedHandler { [weak self] _ in
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0
        Task { @MainActor [weak self] in
          self?.handleFrameCompleted(durationMs: durationMs)
        }
      }
    }

    commandBuffer.present(drawable)
    commandBuffer.commit()
  }

  private func ensureEscapeTexture(width: Int, height: Int) -> MTLTexture? {
    if let existing = escapeFieldTexture, existing.width == width, existing.height == height {
      return existing
    }
    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rg32Float,
      width: width,
      height: height,
      mipmapped: false
    )
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .private
    guard let texture = device.makeTexture(descriptor: descriptor) else {
      return nil
    }
    escapeFieldTexture = texture
    cachedEscapeKey = nil
    return texture
  }

  private func encodeEscapePass(
    into commandBuffer: MTLCommandBuffer,
    target: MTLTexture,
    width: Double,
    height: Double
  ) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store

    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    var uniforms = makeEscapeUniforms(drawableWidth: width, drawableHeight: height)
    encoder.setRenderPipelineState(escapePipelineState)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<EscapeShaderUniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func encodeColorPass(
    into commandBuffer: MTLCommandBuffer,
    renderPass: MTLRenderPassDescriptor,
    escapeTexture: MTLTexture
  ) {
    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPass) else { return }
    var uniforms = makeColorUniforms()
    encoder.setRenderPipelineState(colorPipelineState)
    encoder.setFragmentTexture(escapeTexture, index: 0)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ColorShaderUniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func makeEscapeUniforms(drawableWidth: Double, drawableHeight: Double) -> EscapeShaderUniforms {
    let scale = FractalMath.unitsPerPoint(
      viewportSize: Size2D(width: drawableWidth, height: drawableHeight),
      zoom: snapshot.viewport.zoom
    )
    let centerRe = snapshot.viewport.centerReal.float32Pair
    let centerIm = snapshot.viewport.centerImag.float32Pair
    let scalePair = DoubleFloat(scale).float32Pair
    let juliaRe = DoubleFloat(snapshot.juliaReal).float32Pair
    let juliaIm = DoubleFloat(snapshot.juliaImag).float32Pair

    return EscapeShaderUniforms(
      centerRealHi: centerRe.hi,
      centerRealLo: centerRe.lo,
      centerImagHi: centerIm.hi,
      centerImagLo: centerIm.lo,
      scaleHi: scalePair.hi,
      scaleLo: scalePair.lo,
      juliaRealHi: juliaRe.hi,
      juliaRealLo: juliaRe.lo,
      juliaImagHi: juliaIm.hi,
      juliaImagLo: juliaIm.lo,
      viewportWidth: Float(drawableWidth),
      viewportHeight: Float(drawableHeight),
      maxIterations: UInt32(max(1, snapshot.maxIterations)),
      fractalKind: snapshot.fractal == .julia ? 1 : 0
    )
  }

  private func makeColorUniforms() -> ColorShaderUniforms {
    let palette = snapshot.palette.activePalette
    let interior = snapshot.palette.resolvedInteriorColor
    return ColorShaderUniforms(
      paletteOffset: Float(snapshot.palette.offset),
      paletteDensity: Float(snapshot.palette.density),
      isSmoothColoring: snapshot.palette.coloringMode == .smooth ? 1 : 0,
      padding0: 0,
      stop0: Self.simdColor(palette.stop0),
      stop1: Self.simdColor(palette.stop1),
      stop2: Self.simdColor(palette.stop2),
      stop3: Self.simdColor(palette.stop3),
      stop4: Self.simdColor(palette.stop4),
      interiorColor: Self.simdColor(interior)
    )
  }

  private func scheduleSharpeningIndicator() {
    sharpeningDelayTask?.cancel()
    sharpeningDelayTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(150))
      guard !Task.isCancelled, let self else { return }
      if !self.sharpeningIndicatorVisible {
        self.sharpeningIndicatorVisible = true
        self.onSharpeningChanged?(true)
      }
    }
  }

  private func handleFrameCompleted(durationMs: Double) {
    lastFrameDurationMs = durationMs
    sharpeningDelayTask?.cancel()
    sharpeningDelayTask = nil
    if sharpeningIndicatorVisible {
      sharpeningIndicatorVisible = false
      onSharpeningChanged?(false)
    }
  }

  private static func simdColor(_ color: FractalisCore.RGBColor) -> SIMD4<Float> {
    SIMD4<Float>(Float(color.r), Float(color.g), Float(color.b), 1.0)
  }
}
