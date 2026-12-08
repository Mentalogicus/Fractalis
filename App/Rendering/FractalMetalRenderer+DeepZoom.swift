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

private struct PerturbationPassRequest {
  let target: MTLTexture
  let orbit: ReferenceOrbit
  let orbitBuffer: MTLBuffer
  let targetKey: EscapeCacheKey
  let scissorRects: [PixelRect]?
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

    // During active pinch/pan gestures, cancel background CPU orbit work:
    // pure pans render newly exposed border strips live on GPU using the cached reference orbit,
    // while pinch zooms show a live 60-120fps GPU affine preview.
    if next.isInteracting {
      cancelDeepOrbitComputation()
      return
    }

    let targetKey = makeTargetCacheKey(width: width, height: height, snapshot: next)
    if cachedEscapeKey == targetKey || readyDeepOrbit?.key == targetKey || inFlightDeepKey == targetKey {
      return
    }

    // If we just finished a pan and the already-uploaded GPU reference orbit is still nearby,
    // no CPU reference-orbit recomputation is needed.
    if isCachedOrbitStillCentered(for: targetKey) {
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

  private func isCachedOrbitStillCentered(for targetKey: EscapeCacheKey) -> Bool {
    guard
      let cached = cachedEscapeKey,
      cached.matchesPanInvariants(targetKey),
      let orbit = reusableCachedDeepOrbit(for: targetKey)
    else {
      return false
    }
    let thresholdFactor = targetKey.fractal == .julia ? 0.75 : 1.5
    let maxDrift = Double(min(targetKey.width, targetKey.height)) * thresholdFactor
    return orbitDriftInPixels(from: orbit, to: targetKey) < maxDrift
  }

  private func reusableCachedDeepOrbit(for targetKey: EscapeCacheKey) -> ReferenceOrbit? {
    guard
      let orbit = cachedDeepOrbit,
      refOrbitBuffer != nil,
      orbit.fractal == targetKey.fractal,
      orbit.maxIterations == targetKey.maxIterations,
      !orbit.points.isEmpty
    else {
      return nil
    }
    return orbit
  }

  private func orbitDriftInPixels(from orbit: ReferenceOrbit, to targetKey: EscapeCacheKey) -> Double {
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: targetKey.log10Zoom)
    let scaleExp = FractalMath.unitsPerPointFloatExp(
      viewportSize: Size2D(width: Double(targetKey.width), height: Double(targetKey.height)),
      log10Zoom: targetKey.log10Zoom
    )
    let deltaRe = targetKey.centerRealBig.subtracting(orbit.refReal, precisionBits: bits).floatExpValue
    let deltaIm = targetKey.centerImagBig.subtracting(orbit.refImag, precisionBits: bits).floatExpValue
    let dx = (deltaRe / scaleExp).doubleValue
    let dy = (deltaIm / scaleExp).doubleValue
    guard dx.isFinite, dy.isFinite else { return .infinity }
    return hypot(dx, dy)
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
      guard
        ensureEscapeTextures(width: width, height: height),
        let orbitBuffer = uploadReferenceOrbit(ready.orbit.points)
      else {
        return (.skipped, .blank)
      }
      cachedDeepOrbit = ready.orbit
      let request = PerturbationPassRequest(
        target: escapeTextures[activeTextureIndex],
        orbit: ready.orbit,
        orbitBuffer: orbitBuffer,
        targetKey: targetKey,
        scissorRects: nil
      )
      encodePerturbationPass(into: commandBuffer, request: request)
      cachedEscapeKey = targetKey
      return (.fullRedraw, .direct)
    }

    if let panOutcome = applyDeepPanIfPossible(in: commandBuffer, targetKey: targetKey) {
      return (panOutcome, .direct)
    }

    // No ready deep frame yet (e.g. active pinch-zoom or initial cold-launch orbit):
    // ensure we have a texture to bind and compute a live GPU affine preview transform.
    if escapeTextures.isEmpty {
      guard ensureEscapeTextures(width: width, height: height) else {
        return (.skipped, .blank)
      }
      return (.skipped, .blank)
    }

    let preview = computePreviewTransform(drawableWidth: width, drawableHeight: height)
    return (.skipped, preview)
  }

  private func applyDeepPanIfPossible(
    in commandBuffer: MTLCommandBuffer,
    targetKey: EscapeCacheKey
  ) -> EscapePassOutcome? {
    guard
      let cached = cachedEscapeKey,
      cached.matchesPanInvariants(targetKey),
      let orbit = reusableCachedDeepOrbit(for: targetKey),
      let orbitBuffer = refOrbitBuffer,
      escapeTextures.count == 2,
      escapeTextures[0].width == targetKey.width,
      escapeTextures[0].height == targetKey.height
    else {
      return nil
    }

    let plan = makeDeepPanPlan(from: cached, to: targetKey)
    if plan.isNoOp {
      return .skipped
    }

    if let copy = plan.blitCopy {
      let source = escapeTextures[activeTextureIndex]
      let destinationIndex = 1 - activeTextureIndex
      let destination = escapeTextures[destinationIndex]

      encodeBlitCopy(into: commandBuffer, from: source, to: destination, copy: copy)
      var alignedKey = targetKey
      alignedKey.centerRealBig = plan.alignedCenterReal
      alignedKey.centerImagBig = plan.alignedCenterImag
      let request = PerturbationPassRequest(
        target: destination,
        orbit: orbit,
        orbitBuffer: orbitBuffer,
        targetKey: alignedKey,
        scissorRects: plan.dirtyRects
      )
      encodePerturbationPass(into: commandBuffer, request: request)
      activeTextureIndex = destinationIndex
      cachedEscapeKey = alignedKey
      return .incrementalPan
    }

    let request = PerturbationPassRequest(
      target: escapeTextures[activeTextureIndex],
      orbit: orbit,
      orbitBuffer: orbitBuffer,
      targetKey: targetKey,
      scissorRects: nil
    )
    encodePerturbationPass(into: commandBuffer, request: request)
    cachedEscapeKey = targetKey
    return .fullRedraw
  }

  private func makeDeepPanPlan(from cached: EscapeCacheKey, to targetKey: EscapeCacheKey) -> DeepPanTilePlan {
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: targetKey.log10Zoom)
    let viewportSize = Size2D(width: Double(targetKey.width), height: Double(targetKey.height))
    let scaleBig = FractalMath.unitsPerPointBigFloat(
      viewportSize: viewportSize,
      log10Zoom: targetKey.log10Zoom,
      precisionBits: bits
    )
    let scaleExp = FractalMath.unitsPerPointFloatExp(
      viewportSize: viewportSize,
      log10Zoom: targetKey.log10Zoom
    )
    return DeepPanTilePlan.plan(
      for: DeepPanTileRequest(
        width: targetKey.width,
        height: targetKey.height,
        cachedCenterReal: cached.centerRealBig,
        cachedCenterImag: cached.centerImagBig,
        targetCenterReal: targetKey.centerRealBig,
        targetCenterImag: targetKey.centerImagBig,
        scaleBig: scaleBig,
        scaleExp: scaleExp,
        precisionBits: bits
      )
    )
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
    request: PerturbationPassRequest
  ) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = request.target
    pass.colorAttachments[0].loadAction = request.scissorRects == nil ? .dontCare : .load
    pass.colorAttachments[0].storeAction = .store

    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    let targetKey = request.targetKey
    let orbit = request.orbit
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: targetKey.log10Zoom)
    let refOffsetReBig = targetKey.centerRealBig.subtracting(orbit.refReal, precisionBits: bits)
    let refOffsetImBig = targetKey.centerImagBig.subtracting(orbit.refImag, precisionBits: bits)
    let viewportSize = Size2D(width: Double(request.target.width), height: Double(request.target.height))

    if targetKey.log10Zoom >= FractalMath.scaledPerturbationThresholdLog10 {
      var uniforms = makeScaledPerturbUniforms(
        request: request,
        refOffsetRe: refOffsetReBig.floatExpValue,
        refOffsetIm: refOffsetImBig.floatExpValue,
        viewportSize: viewportSize
      )
      encoder.setRenderPipelineState(perturbScaledPipelineState)
      encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PerturbScaledShaderUniforms>.stride, index: 0)
    } else {
      var uniforms = makeFloatPerturbUniforms(
        request: request,
        refOffsetRe: Float(refOffsetReBig.doubleValue),
        refOffsetIm: Float(refOffsetImBig.doubleValue),
        viewportSize: viewportSize
      )
      encoder.setRenderPipelineState(perturbFloatPipelineState)
      encoder.setFragmentBytes(&uniforms, length: MemoryLayout<PerturbFloatShaderUniforms>.stride, index: 0)
    }

    encoder.setFragmentBuffer(request.orbitBuffer, offset: 0, index: 1)

    if let rects = request.scissorRects {
      for rect in rects {
        encoder.setScissorRect(MTLScissorRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      }
    } else {
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    encoder.endEncoding()
  }

  private func makeScaledPerturbUniforms(
    request: PerturbationPassRequest,
    refOffsetRe: FloatExp,
    refOffsetIm: FloatExp,
    viewportSize: Size2D
  ) -> PerturbScaledShaderUniforms {
    let targetKey = request.targetKey
    let scaleFE = FractalMath.unitsPerPointFloatExp(viewportSize: viewportSize, log10Zoom: targetKey.log10Zoom)
    return PerturbScaledShaderUniforms(
      refOffsetReM: refOffsetRe.mantissa,
      refOffsetReE: refOffsetRe.exponent,
      refOffsetImM: refOffsetIm.mantissa,
      refOffsetImE: refOffsetIm.exponent,
      scaleM: scaleFE.mantissa,
      scaleE: scaleFE.exponent,
      viewportWidth: Float(request.target.width),
      viewportHeight: Float(request.target.height),
      juliaRe: Float(targetKey.juliaRealBig.doubleValue),
      juliaIm: Float(targetKey.juliaImagBig.doubleValue),
      maxIterations: UInt32(max(1, targetKey.maxIterations)),
      orbitLength: UInt32(request.orbit.points.count),
      fractalKind: targetKey.fractal == .julia ? 1 : 0
    )
  }

  private func makeFloatPerturbUniforms(
    request: PerturbationPassRequest,
    refOffsetRe: Float,
    refOffsetIm: Float,
    viewportSize: Size2D
  ) -> PerturbFloatShaderUniforms {
    let targetKey = request.targetKey
    let scale = FractalMath.unitsPerPoint(viewportSize: viewportSize, zoom: targetKey.zoom)
    return PerturbFloatShaderUniforms(
      refOffsetRe: refOffsetRe,
      refOffsetIm: refOffsetIm,
      scale: Float(scale),
      viewportWidth: Float(request.target.width),
      viewportHeight: Float(request.target.height),
      juliaRe: Float(targetKey.juliaRealBig.doubleValue),
      juliaIm: Float(targetKey.juliaImagBig.doubleValue),
      maxIterations: UInt32(max(1, targetKey.maxIterations)),
      orbitLength: UInt32(request.orbit.points.count),
      fractalKind: targetKey.fractal == .julia ? 1 : 0
    )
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
