import FractalisCore
import Metal
import MetalKit
import QuartzCore
import simd

struct ChaosRuleGPU {
  var a: Float
  var b: Float
  var c: Float
  var d: Float
  var e: Float
  var f: Float
  var cdf: Float
  var padding: Float
}

struct ChaosRuleTableGPU {
  var rule0: ChaosRuleGPU
  var rule1: ChaosRuleGPU
  var rule2: ChaosRuleGPU
  var rule3: ChaosRuleGPU
  var rule4: ChaosRuleGPU
  var rule5: ChaosRuleGPU
  var rule6: ChaosRuleGPU
  var rule7: ChaosRuleGPU
}

struct ChaosComputeDispatch {
  var threadCount: Int
  var stepsPerThread: Int
  var width: Int
  var height: Int
}

struct ChaosComputeShaderUniforms {
  var rules: ChaosRuleTableGPU
  var centerX: Float
  var centerY: Float
  var invScale: Float
  var viewportWidth: Float
  var viewportHeight: Float
  var ruleCount: UInt32
  var stepsPerThread: UInt32
  var seedOffset: UInt32
  var width: UInt32
  var height: UInt32
}

struct ChaosColorShaderUniforms {
  var base: ColorShaderUniforms
  var width: UInt32
  var height: UInt32
  var coloringMode: UInt32
  var highlightedRule: Int32
  var normScale: Float
  var paddingA: Float
  var paddingB: Float
  var paddingC: Float
}

struct ChaosCacheKey: Equatable {
  var presetID: ChaosPresetID
  var transforms: [AffineTransform2D]
  var viewport: ViewportState
  var replayToken: UInt64
  var width: Int
  var height: Int
}

extension FractalMetalRenderer {
  func chaosNeedsMorePoints(for snap: RenderSnapshot) -> Bool {
    guard snap.fractal == .chaos else { return false }
    let width = Int(attachedView?.drawableSize.width ?? 0)
    let height = Int(attachedView?.drawableSize.height ?? 0)
    if width < 1 || height < 1 { return true }
    let targetKey = makeChaosCacheKey(for: snap, width: width, height: height)
    if cachedChaosKey != targetKey { return true }
    return chaosPlottedPoints < snap.chaos.pointBudget
  }

  func makeChaosCacheKey(for snap: RenderSnapshot, width: Int, height: Int) -> ChaosCacheKey {
    ChaosCacheKey(
      presetID: snap.chaos.presetID,
      transforms: snap.chaos.transforms,
      viewport: snap.viewport,
      replayToken: snap.chaosReplayToken,
      width: width,
      height: height
    )
  }

  func drawChaosFrame(
    in view: MTKView,
    commandBuffer: MTLCommandBuffer,
    renderPass: MTLRenderPassDescriptor,
    width: Int,
    height: Int
  ) {
    guard ensureChaosHistogramBuffer(width: width, height: height), let histogram = chaosHistogramBuffer else {
      return
    }

    let targetKey = makeChaosCacheKey(for: snapshot, width: width, height: height)
    if cachedChaosKey != targetKey || snapshot.isInteracting {
      clearChaosHistogram(in: commandBuffer, buffer: histogram, pixelCount: width * height)
      cachedChaosKey = targetKey
      chaosPlottedPoints = 0
      lastReportedChaosBucket = -1
      chaosBatchIndex &+= 1
    }

    runChaosAccumulationIfNeeded(
      in: view,
      commandBuffer: commandBuffer,
      histogram: histogram,
      width: width,
      height: height
    )
    encodeChaosColorPass(
      into: commandBuffer,
      renderPass: renderPass,
      histogram: histogram,
      width: width,
      height: height
    )
  }

  private func runChaosAccumulationIfNeeded(
    in view: MTKView,
    commandBuffer: MTLCommandBuffer,
    histogram: MTLBuffer,
    width: Int,
    height: Int
  ) {
    if snapshot.isInteracting {
      let previewThreads = 2_048
      let previewSteps = scaledChaosSteps(baseSteps: 40, zoom: snapshot.viewport.zoom)
      encodeChaosCompute(
        into: commandBuffer,
        histogram: histogram,
        dispatch: ChaosComputeDispatch(
          threadCount: previewThreads,
          stepsPerThread: previewSteps,
          width: width,
          height: height
        )
      )
      chaosPlottedPoints = min(snapshot.chaos.pointBudget, previewThreads * 40)
      chaosBatchIndex &+= 1
      reportChaosPointsIfNeeded(chaosPlottedPoints)
      return
    }

    guard snapshot.isChaosPlaying && chaosPlottedPoints < snapshot.chaos.pointBudget else { return }
    let remaining = snapshot.chaos.pointBudget - chaosPlottedPoints
    let batchPoints = min(remaining, max(16_384, snapshot.chaos.pointBudget / 45))
    let threads = 1_024
    let baseSteps = max(4, (batchPoints + threads - 1) / threads)
    let actualSteps = scaledChaosSteps(baseSteps: baseSteps, zoom: snapshot.viewport.zoom)
    encodeChaosCompute(
      into: commandBuffer,
      histogram: histogram,
      dispatch: ChaosComputeDispatch(
        threadCount: threads,
        stepsPerThread: actualSteps,
        width: width,
        height: height
      )
    )
    chaosPlottedPoints = min(snapshot.chaos.pointBudget, chaosPlottedPoints + threads * baseSteps)
    chaosBatchIndex &+= 1
    reportChaosPointsIfNeeded(chaosPlottedPoints)

    if chaosPlottedPoints >= snapshot.chaos.pointBudget && !snapshot.isCyclingPalette {
      view.isPaused = true
      view.enableSetNeedsDisplay = true
    }
  }

  private func scaledChaosSteps(baseSteps: Int, zoom: Double) -> Int {
    let zoomBoost = max(1.0, min(8.0, sqrt(max(1.0, zoom))))
    return min(256, max(4, Int((Double(baseSteps) * zoomBoost).rounded())))
  }

  private func ensureChaosHistogramBuffer(width: Int, height: Int) -> Bool {
    let requiredBytes = max(1, width * height) * 2 * MemoryLayout<UInt32>.stride
    let matchesSize = chaosBufferWidth == width && chaosBufferHeight == height
    if let existing = chaosHistogramBuffer, matchesSize, existing.length >= requiredBytes {
      return true
    }
    chaosHistogramBuffer = device.makeBuffer(length: requiredBytes, options: .storageModePrivate)
    chaosBufferWidth = width
    chaosBufferHeight = height
    cachedChaosKey = nil
    chaosPlottedPoints = 0
    return chaosHistogramBuffer != nil
  }

  private func clearChaosHistogram(in commandBuffer: MTLCommandBuffer, buffer: MTLBuffer, pixelCount: Int) {
    guard let blit = commandBuffer.makeBlitCommandEncoder() else { return }
    let byteCount = pixelCount * 2 * MemoryLayout<UInt32>.stride
    blit.fill(buffer: buffer, range: 0..<byteCount, value: 0)
    blit.endEncoding()
  }

  private func encodeChaosCompute(
    into commandBuffer: MTLCommandBuffer,
    histogram: MTLBuffer,
    dispatch: ChaosComputeDispatch
  ) {
    guard let encoder = commandBuffer.makeComputeCommandEncoder() else { return }
    var uniforms = makeChaosComputeUniforms(
      stepsPerThread: dispatch.stepsPerThread,
      width: dispatch.width,
      height: dispatch.height
    )
    encoder.setComputePipelineState(chaosComputePipelineState)
    encoder.setBytes(&uniforms, length: MemoryLayout<ChaosComputeShaderUniforms>.stride, index: 0)
    encoder.setBuffer(histogram, offset: 0, index: 1)

    let tgWidth = min(chaosComputePipelineState.maxTotalThreadsPerThreadgroup, 256)
    let groups = MTLSize(width: (dispatch.threadCount + tgWidth - 1) / tgWidth, height: 1, depth: 1)
    let threadsPerGroup = MTLSize(width: tgWidth, height: 1, depth: 1)
    encoder.dispatchThreadgroups(groups, threadsPerThreadgroup: threadsPerGroup)
    encoder.endEncoding()
  }

  private func makeChaosComputeUniforms(
    stepsPerThread: Int,
    width: Int,
    height: Int
  ) -> ChaosComputeShaderUniforms {
    let preset = snapshot.chaos.activePreset
    let (center, scale) = FractalMath.chaosWorldTransform(
      preset: preset,
      viewport: snapshot.viewport,
      viewportSize: Size2D(width: Double(width), height: Double(height))
    )
    let rules = packChaosRules(snapshot.chaos)
    return ChaosComputeShaderUniforms(
      rules: rules,
      centerX: Float(center.x),
      centerY: Float(center.y),
      invScale: Float(1.0 / max(scale, 1e-12)),
      viewportWidth: Float(width),
      viewportHeight: Float(height),
      ruleCount: UInt32(min(ChaosSettings.maxTransforms, snapshot.chaos.transforms.count)),
      stepsPerThread: UInt32(max(1, stepsPerThread)),
      seedOffset: chaosBatchIndex,
      width: UInt32(width),
      height: UInt32(height)
    )
  }

  private func packChaosRules(_ settings: ChaosSettings) -> ChaosRuleTableGPU {
    let probs = settings.normalizedProbabilities
    var arr = Array(
      repeating: ChaosRuleGPU(a: 0, b: 0, c: 0, d: 0, e: 0, f: 0, cdf: 1, padding: 0),
      count: 8
    )
    var running: Double = 0.0
    for idx in 0..<min(8, settings.transforms.count) {
      let rule = settings.transforms[idx]
      running += probs[idx]
      let cdfVal = idx == settings.transforms.count - 1 ? 1.0 : running
      arr[idx] = ChaosRuleGPU(
        a: Float(rule.a),
        b: Float(rule.b),
        c: Float(rule.c),
        d: Float(rule.d),
        e: Float(rule.e),
        f: Float(rule.f),
        cdf: Float(cdfVal),
        padding: 0
      )
    }
    return ChaosRuleTableGPU(
      rule0: arr[0],
      rule1: arr[1],
      rule2: arr[2],
      rule3: arr[3],
      rule4: arr[4],
      rule5: arr[5],
      rule6: arr[6],
      rule7: arr[7]
    )
  }

  private func encodeChaosColorPass(
    into commandBuffer: MTLCommandBuffer,
    renderPass: MTLRenderPassDescriptor,
    histogram: MTLBuffer,
    width: Int,
    height: Int
  ) {
    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPass) else { return }
    let baseUniforms = makeColorUniforms(
      drawableWidth: Float(width),
      drawableHeight: Float(height),
      preview: .direct
    )
    let densityNorm = max(2.2, log2(1.0 + Double(max(chaosPlottedPoints, 16_000)) / 9_000.0) * 1.35)
    var uniforms = ChaosColorShaderUniforms(
      base: baseUniforms,
      width: UInt32(width),
      height: UInt32(height),
      coloringMode: snapshot.chaos.coloringMode == .byTransform ? 1 : 0,
      highlightedRule: Int32(snapshot.highlightedChaosTransformIndex ?? -1),
      normScale: Float(densityNorm),
      paddingA: 0,
      paddingB: 0,
      paddingC: 0
    )

    encoder.setRenderPipelineState(chaosColorPipelineState)
    encoder.setFragmentBuffer(histogram, offset: 0, index: 0)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ChaosColorShaderUniforms>.stride, index: 1)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func reportChaosPointsIfNeeded(_ count: Int) {
    let bucket = count / 10_000
    if bucket != lastReportedChaosBucket || count >= snapshot.chaos.pointBudget {
      lastReportedChaosBucket = bucket
      Task { @MainActor [weak self] in
        self?.onChaosPointsChanged?(count)
      }
    }
  }
}
