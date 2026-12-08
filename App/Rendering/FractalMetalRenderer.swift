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

/// Uniform layout mirroring `PerturbFloatUniforms` in `FractalShaders.metal`.
struct PerturbFloatShaderUniforms {
  var refOffsetRe: Float
  var refOffsetIm: Float
  var scale: Float
  var viewportWidth: Float
  var viewportHeight: Float
  var juliaRe: Float
  var juliaIm: Float
  var maxIterations: UInt32
  var orbitLength: UInt32
  var fractalKind: UInt32
}

/// Uniform layout mirroring `PerturbScaledUniforms` in `FractalShaders.metal`.
struct PerturbScaledShaderUniforms {
  var refOffsetReM: Float
  var refOffsetReE: Int32
  var refOffsetImM: Float
  var refOffsetImE: Int32
  var scaleM: Float
  var scaleE: Int32
  var viewportWidth: Float
  var viewportHeight: Float
  var juliaRe: Float
  var juliaIm: Float
  var maxIterations: UInt32
  var orbitLength: UInt32
  var fractalKind: UInt32
}

/// Uniform layout mirroring `ColorUniforms` in `FractalShaders.metal`.
struct ColorShaderUniforms {
  var paletteOffset: Float
  var paletteDensity: Float
  var isSmoothColoring: UInt32
  var hasPreviewTransform: UInt32
  var previewScale: Float
  var previewOffsetX: Float
  var previewOffsetY: Float
  var drawableWidth: Float
  var drawableHeight: Float
  var padding0: Float
  var padding1: Float
  var padding2: Float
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
  var juliaRealBig: BigFloat
  var juliaImagBig: BigFloat
  var palette: PaletteSettings
  var isCyclingPalette: Bool
  var isInteracting: Bool
  var chaos: ChaosSettings
  var isChaosPlaying: Bool
  var chaosReplayToken: UInt64
  var highlightedChaosTransformIndex: Int?

  var juliaReal: Double { juliaRealBig.doubleValue }
  var juliaImag: Double { juliaImagBig.doubleValue }
}

struct EscapeCacheKey: Equatable {
  var fractal: FractalKind
  var centerRealBig: BigFloat
  var centerImagBig: BigFloat
  var log10Zoom: Double
  var maxIterations: Int
  var juliaRealBig: BigFloat
  var juliaImagBig: BigFloat
  var width: Int
  var height: Int

  var centerReal: DoubleFloat { centerRealBig.doubleFloatValue }
  var centerImag: DoubleFloat { centerImagBig.doubleFloatValue }
  var zoom: Double {
    log10Zoom < 308.0 ? pow(10.0, log10Zoom) : .greatestFiniteMagnitude
  }

  func matchesPanInvariants(_ other: EscapeCacheKey) -> Bool {
    fractal == other.fractal
      && abs(log10Zoom - other.log10Zoom) < 1e-12
      && maxIterations == other.maxIterations
      && juliaRealBig == other.juliaRealBig
      && juliaImagBig == other.juliaImagBig
      && width == other.width
      && height == other.height
  }

  func matchesPreviewFamily(_ snapshot: RenderSnapshot) -> Bool {
    guard fractal == snapshot.fractal else { return false }
    if fractal == .julia {
      return juliaRealBig == snapshot.juliaRealBig && juliaImagBig == snapshot.juliaImagBig
    }
    return true
  }
}

struct EscapePassParameters {
  var centerReal: DoubleFloat
  var centerImag: DoubleFloat
  var scale: Double
}

struct PreviewTransform {
  var mode: UInt32  // 0 = direct 1:1, 1 = affine preview, 2 = blank interior
  var scale: Float
  var offsetX: Float
  var offsetY: Float

  static let direct = PreviewTransform(mode: 0, scale: 1.0, offsetX: 0.0, offsetY: 0.0)
  static let blank = PreviewTransform(mode: 2, scale: 1.0, offsetX: 0.0, offsetY: 0.0)
}

struct ReadyDeepOrbit {
  var key: EscapeCacheKey
  var orbit: ReferenceOrbit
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
  let perturbFloatPipelineState: MTLRenderPipelineState
  let perturbScaledPipelineState: MTLRenderPipelineState
  let colorPipelineState: MTLRenderPipelineState
  let chaosComputePipelineState: MTLComputePipelineState
  let chaosColorPipelineState: MTLRenderPipelineState

  var snapshot: RenderSnapshot
  weak var attachedView: MTKView?
  var onSharpeningChanged: ((Bool) -> Void)?
  var onDeepProgressChanged: ((Double?) -> Void)?
  var onViewportSizeChanged: ((Size2D) -> Void)?
  var onAdvancePaletteCycle: ((Double) -> Double)?
  var onChaosPointsChanged: ((Int) -> Void)?

  var escapeTextures: [MTLTexture] = []
  var activeTextureIndex = 0
  var cachedEscapeKey: EscapeCacheKey?

  var chaosHistogramBuffer: MTLBuffer?
  var chaosBufferWidth = 0
  var chaosBufferHeight = 0
  var cachedChaosKey: ChaosCacheKey?
  var chaosPlottedPoints = 0
  var chaosBatchIndex: UInt32 = 0
  var lastReportedChaosBucket = -1

  var deepOrbitTask: Task<Void, Never>?
  var deepCancelFlag: AtomicCancelFlag?
  var inFlightDeepKey: EscapeCacheKey?
  var readyDeepOrbit: ReadyDeepOrbit?
  var cachedDeepOrbit: ReferenceOrbit?
  var deepGeneration: UInt64 = 0
  var refOrbitBuffer: MTLBuffer?

  var resolutionPolicy = AdaptiveResolutionPolicy()
  var sharpeningIndicatorVisible = false
  var sharpeningDelayTask: Task<Void, Never>?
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
      let perturbFloatFunction = library.makeFunction(name: "fractalPerturbFloatFragment"),
      let perturbScaledFunction = library.makeFunction(name: "fractalPerturbScaledFragment"),
      let colorFunction = library.makeFunction(name: "fractalColorFragment"),
      let chaosComputeFunction = library.makeFunction(name: "chaosAccumulateKernel"),
      let chaosColorFunction = library.makeFunction(name: "chaosColorFragment"),
      let escapePipeline = Self.makePipeline(
        device: device,
        vertex: vertexFunction,
        fragment: escapeFunction,
        pixelFormat: .rg32Float
      ),
      let perturbFloatPipeline = Self.makePipeline(
        device: device,
        vertex: vertexFunction,
        fragment: perturbFloatFunction,
        pixelFormat: .rg32Float
      ),
      let perturbScaledPipeline = Self.makePipeline(
        device: device,
        vertex: vertexFunction,
        fragment: perturbScaledFunction,
        pixelFormat: .rg32Float
      ),
      let colorPipeline = Self.makePipeline(
        device: device,
        vertex: vertexFunction,
        fragment: colorFunction,
        pixelFormat: pixelFormat
      ),
      let chaosComputePipeline = try? device.makeComputePipelineState(function: chaosComputeFunction),
      let chaosColorPipeline = Self.makePipeline(
        device: device,
        vertex: vertexFunction,
        fragment: chaosColorFunction,
        pixelFormat: pixelFormat
      )
    else {
      return nil
    }

    self.device = device
    self.commandQueue = queue
    self.escapePipelineState = escapePipeline
    self.perturbFloatPipelineState = perturbFloatPipeline
    self.perturbScaledPipelineState = perturbScaledPipeline
    self.colorPipelineState = colorPipeline
    self.chaosComputePipelineState = chaosComputePipeline
    self.chaosColorPipelineState = chaosColorPipeline
    self.snapshot = initialSnapshot
    super.init()
  }

  private static func makePipeline(
    device: MTLDevice,
    vertex: MTLFunction,
    fragment: MTLFunction,
    pixelFormat: MTLPixelFormat
  ) -> MTLRenderPipelineState? {
    let descriptor = MTLRenderPipelineDescriptor()
    descriptor.vertexFunction = vertex
    descriptor.fragmentFunction = fragment
    descriptor.colorAttachments[0].pixelFormat = pixelFormat
    return try? device.makeRenderPipelineState(descriptor: descriptor)
  }

  func updateSnapshot(_ next: RenderSnapshot, in view: MTKView) {
    attachedView = view
    let wasCycling = snapshot.isCyclingPalette
    snapshot = next

    if next.fractal == .chaos {
      cancelDeepOrbitComputation()
      resolutionPolicy.update(isInteracting: false, isPurePan: false)
      applyResolutionScale(to: view)
    } else if next.viewport.isDeepZoom {
      if !next.isInteracting {
        resolutionPolicy.update(isInteracting: false, isPurePan: false)
        applyResolutionScale(to: view)
      }
      scheduleDeepZoomIfNeeded(for: next, in: view)
    } else {
      cancelDeepOrbitComputation()
      let isPurePan = computeIsPurePan(for: next)
      resolutionPolicy.update(isInteracting: next.isInteracting, isPurePan: isPurePan)
      applyResolutionScale(to: view)
    }

    updateDisplayLinkMode(for: next, wasCycling: wasCycling, in: view)
  }

  private func updateDisplayLinkMode(for next: RenderSnapshot, wasCycling: Bool, in view: MTKView) {
    if next.isCyclingPalette && !wasCycling {
      lastCycleTimestamp = CACurrentMediaTime()
    } else if !next.isCyclingPalette {
      lastCycleTimestamp = nil
    }

    let needsChaosLoop =
      next.fractal == .chaos
      && next.isChaosPlaying
      && !next.isInteracting
      && chaosNeedsMorePoints(for: next)
    let needsContinuous = next.isCyclingPalette || needsChaosLoop

    if needsContinuous {
      view.enableSetNeedsDisplay = false
      view.isPaused = false
    } else {
      view.isPaused = true
      view.enableSetNeedsDisplay = true
      requestDraw(in: view)
    }
  }

  private func computeIsPurePan(for next: RenderSnapshot) -> Bool {
    guard let cached = cachedEscapeKey else { return false }
    return cached.fractal == next.fractal
      && abs(cached.log10Zoom - next.viewport.log10Zoom) < 1e-12
      && cached.maxIterations == next.maxIterations
      && cached.juliaRealBig == next.juliaRealBig
      && cached.juliaImagBig == next.juliaImagBig
  }

  func handleLayout(in view: MTKView) {
    attachedView = view
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    onViewportSizeChanged?(Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height)))
    applyResolutionScale(to: view)
    if snapshot.fractal != .chaos && snapshot.viewport.isDeepZoom {
      scheduleDeepZoomIfNeeded(for: snapshot, in: view)
    }
    updateDisplayLinkMode(for: snapshot, wasCycling: snapshot.isCyclingPalette, in: view)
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
    attachedView = view
    guard view.bounds.width > 0, view.bounds.height > 0 else { return }
    onViewportSizeChanged?(Size2D(width: Double(view.bounds.width), height: Double(view.bounds.height)))
    if snapshot.fractal != .chaos && snapshot.viewport.isDeepZoom {
      scheduleDeepZoomIfNeeded(for: snapshot, in: view)
    }
    updateDisplayLinkMode(for: snapshot, wasCycling: snapshot.isCyclingPalette, in: view)
  }

  func draw(in view: MTKView) {
    attachedView = view
    let texW = Int(view.drawableSize.width)
    let texH = Int(view.drawableSize.height)
    guard
      view.bounds.width > 0,
      view.bounds.height > 0,
      texW >= 1,
      texH >= 1,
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

    if snapshot.fractal == .chaos {
      drawChaosFrame(in: view, commandBuffer: commandBuffer, renderPass: renderPass, width: texW, height: texH)
      commandBuffer.present(drawable)
      commandBuffer.commit()
      return
    }

    let drawResult = encodeGeometryIfNeeded(in: commandBuffer, width: texW, height: texH)
    guard !escapeTextures.isEmpty else {
      return
    }

    let activeTexture = escapeTextures[activeTextureIndex]
    encodeColorPass(
      into: commandBuffer,
      renderPass: renderPass,
      escapeTexture: activeTexture,
      drawableSize: CGSize(width: texW, height: texH),
      preview: drawResult.preview
    )

    if drawResult.outcome != .skipped {
      let wasIncrementalPan = drawResult.outcome == .incrementalPan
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
}
