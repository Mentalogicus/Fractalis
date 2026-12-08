import FractalisCore
import Metal
import MetalKit
import QuartzCore
import Synchronization

/// Lock-free cancellation flag safe to poll inside tight CPU reference-orbit loops.
final class AtomicCancelFlag: Sendable {
  private let flag = Atomic<Bool>(false)

  func cancel() {
    flag.store(true, ordering: .relaxed)
  }

  var isCancelled: Bool {
    flag.load(ordering: .relaxed)
  }
}

/// Lock-free throttle gate for background progress callbacks (shows progress after 300ms, max ~20Hz).
private final class ProgressThrottleGate: Sendable {
  private let startNs: UInt64
  private let lastEmitNs: Atomic<UInt64>

  init() {
    let now = DispatchTime.now().uptimeNanoseconds
    self.startNs = now
    self.lastEmitNs = Atomic<UInt64>(0)
  }

  func shouldEmit(progress: Double) -> Bool {
    let now = DispatchTime.now().uptimeNanoseconds
    guard now &- startNs >= 300_000_000 else { return false }
    let previous = lastEmitNs.load(ordering: .relaxed)
    if progress >= 1.0 || now &- previous >= 50_000_000 {
      lastEmitNs.store(now, ordering: .relaxed)
      return true
    }
    return false
  }
}

extension FractalMetalRenderer {
  func cancelDeepOrbitComputation() {
    deepCancelFlag?.cancel()
    deepCancelFlag = nil
    deepOrbitTask?.cancel()
    deepOrbitTask = nil
    inFlightDeepKey = nil
    readyDeepOrbit = nil
    onDeepProgressChanged?(nil)
    clearSharpeningIndicator()
  }

  func scheduleDeepZoomIfNeeded(for next: RenderSnapshot, in view: MTKView) {
    let width = Int(view.drawableSize.width)
    let height = Int(view.drawableSize.height)
    guard width >= 1, height >= 1 else { return }

    // During active pinch/pan gestures, cancel background CPU orbit work and let Pass 2
    // render the live GPU-transformed preview at 60-120fps.
    if next.isInteracting {
      cancelDeepOrbitComputation()
      return
    }

    let targetKey = makeTargetCacheKey(width: width, height: height, snapshot: next)
    if cachedEscapeKey == targetKey || readyDeepOrbit?.key == targetKey || inFlightDeepKey == targetKey {
      return
    }

    cancelDeepOrbitComputation()
    deepGeneration &+= 1
    let generation = deepGeneration
    inFlightDeepKey = targetKey

    let cancelFlag = AtomicCancelFlag()
    deepCancelFlag = cancelFlag
    let throttle = ProgressThrottleGate()
    let request = makeOrbitRequest(for: targetKey)

    scheduleSharpeningIndicator()

    deepOrbitTask = Task.detached(priority: .userInitiated) { [weak self] in
      let orbit = ReferenceOrbit.compute(
        request: request,
        shouldCancel: { cancelFlag.isCancelled },
        onProgress: { [weak self] progress in
          guard !cancelFlag.isCancelled, throttle.shouldEmit(progress: progress) else { return }
          Task { @MainActor [weak self] in
            guard let self, self.deepGeneration == generation else { return }
            self.onDeepProgressChanged?(progress)
          }
        }
      )

      Task { @MainActor [weak self] in
        guard let self, self.deepGeneration == generation else { return }
        self.finishDeepOrbitComputation(orbit: orbit, targetKey: targetKey)
      }
    }
  }

  private func makeOrbitRequest(for targetKey: EscapeCacheKey) -> ReferenceOrbitRequest {
    let precisionBits = BigFloat.requiredPrecisionBits(forLog10Zoom: targetKey.log10Zoom)
    let viewportSize = Size2D(width: Double(targetKey.width), height: Double(targetKey.height))
    let scalePerPixel = FractalMath.unitsPerPointBigFloat(
      viewportSize: viewportSize,
      log10Zoom: targetKey.log10Zoom,
      precisionBits: precisionBits
    )
    return ReferenceOrbitRequest(
      fractal: targetKey.fractal,
      centerReal: targetKey.centerRealBig,
      centerImag: targetKey.centerImagBig,
      juliaReal: targetKey.juliaRealBig,
      juliaImag: targetKey.juliaImagBig,
      scalePerPixel: scalePerPixel,
      viewportSize: viewportSize,
      maxIterations: targetKey.maxIterations,
      precisionBits: precisionBits
    )
  }

  private func finishDeepOrbitComputation(orbit: ReferenceOrbit?, targetKey: EscapeCacheKey) {
    inFlightDeepKey = nil
    deepOrbitTask = nil
    deepCancelFlag = nil
    onDeepProgressChanged?(nil)

    guard let orbit else {
      clearSharpeningIndicator()
      return
    }

    readyDeepOrbit = ReadyDeepOrbit(key: targetKey, orbit: orbit)
    if let mtkView = attachedView {
      requestDraw(in: mtkView)
    }
  }

  func encodeDeepGeometryIfReady(
    in commandBuffer: MTLCommandBuffer,
    width: Int,
    height: Int
  ) -> (outcome: EscapePassOutcome, preview: PreviewTransform) {
    let targetKey = makeTargetCacheKey(width: width, height: height)

    if cachedEscapeKey == targetKey && !escapeTextures.isEmpty {
      return (.skipped, .direct)
    }

    if let ready = readyDeepOrbit, ready.key == targetKey {
      readyDeepOrbit = nil
      guard ensureEscapeTextures(width: width, height: height) else {
        return (.skipped, .blank)
      }
      encodePerturbationPass(
        into: commandBuffer,
        target: escapeTextures[activeTextureIndex],
        orbit: ready.orbit,
        targetKey: targetKey
      )
      cachedEscapeKey = targetKey
      return (.fullRedraw, .direct)
    }

    // No ready deep frame yet: ensure we have at least a texture to bind, and compute live preview transform.
    if escapeTextures.isEmpty {
      guard ensureEscapeTextures(width: width, height: height) else {
        return (.skipped, .blank)
      }
      return (.skipped, .blank)
    }

    let preview = computePreviewTransform(drawableWidth: width, drawableHeight: height)
    return (.skipped, preview)
  }

  private func computePreviewTransform(drawableWidth: Int, drawableHeight: Int) -> PreviewTransform {
    guard
      let cached = cachedEscapeKey,
      cached.matchesPreviewFamily(snapshot)
    else {
      return .blank
    }

    let targetSize = Size2D(width: Double(drawableWidth), height: Double(drawableHeight))
    let cachedSize = Size2D(width: Double(cached.width), height: Double(cached.height))

    let targetScale = FractalMath.unitsPerPointFloatExp(
      viewportSize: targetSize,
      log10Zoom: snapshot.viewport.log10Zoom
    )
    let cachedScale = FractalMath.unitsPerPointFloatExp(
      viewportSize: cachedSize,
      log10Zoom: cached.log10Zoom
    )

    let scaleRatio = (targetScale / cachedScale).doubleValue
    guard scaleRatio.isFinite, scaleRatio > 1e-6, scaleRatio < 1e6 else {
      return .blank
    }

    let bits = max(
      BigFloat.requiredPrecisionBits(forLog10Zoom: max(snapshot.viewport.log10Zoom, cached.log10Zoom)),
      max(snapshot.viewport.centerRealBig.precisionBits, cached.centerRealBig.precisionBits)
    )
    let deltaRe = snapshot.viewport.centerRealBig.subtracting(cached.centerRealBig, precisionBits: bits).floatExpValue
    let deltaIm = snapshot.viewport.centerImagBig.subtracting(cached.centerImagBig, precisionBits: bits).floatExpValue

    let offsetX = (deltaRe / cachedScale).doubleValue
    let offsetY = -(deltaIm / cachedScale).doubleValue
    guard offsetX.isFinite, offsetY.isFinite else {
      return .blank
    }

    return PreviewTransform(
      mode: 1,
      scale: Float(scaleRatio),
      offsetX: Float(offsetX),
      offsetY: Float(offsetY)
    )
  }

  private func encodePerturbationPass(
    into commandBuffer: MTLCommandBuffer,
    target: MTLTexture,
    orbit: ReferenceOrbit,
    targetKey: EscapeCacheKey
  ) {
    guard let orbitBuffer = uploadReferenceOrbit(orbit.points) else { return }

    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = .dontCare
    pass.colorAttachments[0].storeAction = .store

    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: targetKey.log10Zoom)
    let refOffsetReBig = targetKey.centerRealBig.subtracting(orbit.refReal, precisionBits: bits)
    let refOffsetImBig = targetKey.centerImagBig.subtracting(orbit.refImag, precisionBits: bits)
    let viewportSize = Size2D(width: Double(target.width), height: Double(target.height))

    if targetKey.log10Zoom >= FractalMath.scaledPerturbationThresholdLog10 {
      let scaleFE = FractalMath.unitsPerPointFloatExp(
        viewportSize: viewportSize,
        log10Zoom: targetKey.log10Zoom
      )
      let offReFE = refOffsetReBig.floatExpValue
      let offImFE = refOffsetImBig.floatExpValue
      var uniforms = PerturbScaledShaderUniforms(
        refOffsetReM: offReFE.mantissa,
        refOffsetReE: offReFE.exponent,
        refOffsetImM: offImFE.mantissa,
        refOffsetImE: offImFE.exponent,
        scaleM: scaleFE.mantissa,
        scaleE: scaleFE.exponent,
        viewportWidth: Float(target.width),
        viewportHeight: Float(target.height),
        juliaRe: Float(targetKey.juliaRealBig.doubleValue),
        juliaIm: Float(targetKey.juliaImagBig.doubleValue),
        maxIterations: UInt32(max(1, targetKey.maxIterations)),
        orbitLength: UInt32(orbit.points.count),
        fractalKind: targetKey.fractal == .julia ? 1 : 0
      )
      encoder.setRenderPipelineState(perturbScaledPipelineState)
      encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PerturbScaledShaderUniforms>.stride, index: 0)
    } else {
      let scale = FractalMath.unitsPerPoint(viewportSize: viewportSize, zoom: targetKey.zoom)
      var uniforms = PerturbFloatShaderUniforms(
        refOffsetRe: Float(refOffsetReBig.doubleValue),
        refOffsetIm: Float(refOffsetImBig.doubleValue),
        scale: Float(scale),
        viewportWidth: Float(target.width),
        viewportHeight: Float(target.height),
        juliaRe: Float(targetKey.juliaRealBig.doubleValue),
        juliaIm: Float(targetKey.juliaImagBig.doubleValue),
        maxIterations: UInt32(max(1, targetKey.maxIterations)),
        orbitLength: UInt32(orbit.points.count),
        fractalKind: targetKey.fractal == .julia ? 1 : 0
      )
      encoder.setRenderPipelineState(perturbFloatPipelineState)
      encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PerturbFloatShaderUniforms>.stride, index: 0)
    }

    encoder.setFragmentBuffer(orbitBuffer, offset: 0, index: 1)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func uploadReferenceOrbit(_ points: [Float2Point]) -> MTLBuffer? {
    let byteCount = max(1, points.count) * MemoryLayout<Float2Point>.stride
    if refOrbitBuffer == nil || (refOrbitBuffer?.length ?? 0) < byteCount {
      let allocSize = max(byteCount, 16_384)
      refOrbitBuffer = device.makeBuffer(length: allocSize, options: .storageModeShared)
    }
    guard let buffer = refOrbitBuffer else { return nil }
    if !points.isEmpty {
      points.withUnsafeBytes { raw in
        if let base = raw.baseAddress {
          buffer.contents().copyMemory(from: base, byteCount: byteCount)
        }
      }
    }
    return buffer
  }
}
