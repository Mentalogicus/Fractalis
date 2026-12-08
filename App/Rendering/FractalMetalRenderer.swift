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

struct EscapeCacheKey: Equatable {
  var fractal: FractalKind
  var centerReal: DoubleFloat
  var centerImag: DoubleFloat
  var zoom: Double
  var maxIterations: Int
  var juliaReal: Double
  var juliaImag: Double
  var width: Int
  var height: Int

  func matchesPanInvariants(_ other: EscapeCacheKey) -> Bool {
    fractal == other.fractal
      && zoom == other.zoom
      && maxIterations == other.maxIterations
      && juliaReal == other.juliaReal
      && juliaImag == other.juliaImag
      && width == other.width
      && height == other.height
  }
}

struct EscapePassParameters {
  var centerReal: DoubleFloat
  var centerImag: DoubleFloat
  var scale: Double
}

enum EscapePassOutcome {
  case skipped
  case incrementalPan
  case fullRedraw
}

@MainActor
final class FractalMetalRenderer: NSObject, MTKViewDelegate {
  let device: MTLDevice
  let commandQueue: MTLCommandQueue
  let escapePipelineState: MTLRenderPipelineState
  let colorPipelineState: MTLRenderPipelineState

  var snapshot: RenderSnapshot
  var onSharpeningChanged: ((Bool) -> Void)?
  var onViewportSizeChanged: ((Size2D) -> Void)?
  var onAdvancePaletteCycle: ((Double) -> Double)?

  var escapeTextures: [MTLTexture] = []
  var activeTextureIndex = 0
  var cachedEscapeKey: EscapeCacheKey?

  private var resolutionPolicy = AdaptiveResolutionPolicy()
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
    let wasCycling = snapshot.isCyclingPalette
    snapshot = next

    let isPurePan: Bool
    if let cached = cachedEscapeKey {
      isPurePan =
        cached.fractal == next.fractal
        && cached.zoom == next.viewport.zoom
        && cached.maxIterations == next.maxIterations
        && cached.juliaReal == next.juliaReal
        && cached.juliaImag == next.juliaImag
    } else {
      isPurePan = false
    }

    resolutionPolicy.update(isInteracting: next.isInteracting, isPurePan: isPurePan)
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
    let factor: CGFloat = resolutionPolicy.isUsingHalfResolution ? 0.5 : 1.0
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
      ensureEscapeTextures(width: texW, height: texH),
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

    let passOutcome = updateEscapeFieldIfNeeded(in: commandBuffer, width: texW, height: texH)
    let activeTexture = escapeTextures[activeTextureIndex]
    encodeColorPass(into: commandBuffer, renderPass: renderPass, escapeTexture: activeTexture)

    if passOutcome != .skipped {
      let wasIncrementalPan = passOutcome == .incrementalPan
      let startTime = CACurrentMediaTime()
      scheduleSharpeningIndicator()
      commandBuffer.addCompletedHandler { [weak self] _ in
        let durationMs = (CACurrentMediaTime() - startTime) * 1000.0
        Task { @MainActor [weak self] in
          self?.handleFrameCompleted(durationMs: durationMs, wasIncrementalPan: wasIncrementalPan)
        }
      }
    }

    commandBuffer.present(drawable)
    commandBuffer.commit()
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

  private func handleFrameCompleted(durationMs: Double, wasIncrementalPan: Bool) {
    resolutionPolicy.recordPassDuration(durationMs, wasIncrementalPan: wasIncrementalPan)
    sharpeningDelayTask?.cancel()
    sharpeningDelayTask = nil
    if sharpeningIndicatorVisible {
      sharpeningIndicatorVisible = false
      onSharpeningChanged?(false)
    }
  }
}
