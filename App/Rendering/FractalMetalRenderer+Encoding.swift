import FractalisCore
import Metal
import simd

extension FractalMetalRenderer {
  func makeTargetCacheKey(width: Int, height: Int, snapshot: RenderSnapshot? = nil) -> EscapeCacheKey {
    let snap = snapshot ?? self.snapshot
    return EscapeCacheKey(
      fractal: snap.fractal,
      centerRealBig: snap.viewport.centerRealBig,
      centerImagBig: snap.viewport.centerImagBig,
      log10Zoom: snap.viewport.log10Zoom,
      maxIterations: snap.maxIterations,
      juliaRealBig: snap.juliaRealBig,
      juliaImagBig: snap.juliaImagBig,
      width: width,
      height: height
    )
  }

  func encodeGeometryIfNeeded(
    in commandBuffer: MTLCommandBuffer,
    width: Int,
    height: Int
  ) -> (outcome: EscapePassOutcome, preview: PreviewTransform) {
    if snapshot.viewport.isDeepZoom {
      return encodeDeepGeometryIfReady(in: commandBuffer, width: width, height: height)
    }

    guard ensureEscapeTextures(width: width, height: height) else {
      return (.skipped, .blank)
    }
    let outcome = updateShallowEscapeFieldIfNeeded(in: commandBuffer, width: width, height: height)
    return (outcome, .direct)
  }

  private func updateShallowEscapeFieldIfNeeded(
    in commandBuffer: MTLCommandBuffer,
    width: Int,
    height: Int
  ) -> EscapePassOutcome {
    let targetKey = makeTargetCacheKey(width: width, height: height)
    let scale = FractalMath.unitsPerPoint(
      viewportSize: Size2D(width: Double(width), height: Double(height)),
      zoom: snapshot.viewport.zoom
    )

    if let cached = cachedEscapeKey, cached.matchesPanInvariants(targetKey) {
      let plan = PanTilePlan.plan(
        for: PanTileRequest(
          width: width,
          height: height,
          cachedCenterReal: cached.centerReal,
          cachedCenterImag: cached.centerImag,
          targetCenterReal: targetKey.centerReal,
          targetCenterImag: targetKey.centerImag,
          scale: scale
        )
      )
      if plan.isNoOp {
        return .skipped
      }
      if let copy = plan.blitCopy {
        applyIncrementalPan(in: commandBuffer, copy: copy, plan: plan, targetKey: targetKey, scale: scale)
        return .incrementalPan
      }
    }

    let target = escapeTextures[activeTextureIndex]
    let params = EscapePassParameters(
      centerReal: targetKey.centerReal,
      centerImag: targetKey.centerImag,
      scale: scale
    )
    encodeEscapePass(into: commandBuffer, target: target, params: params, scissorRects: nil)
    cachedEscapeKey = targetKey
    return .fullRedraw
  }

  private func applyIncrementalPan(
    in commandBuffer: MTLCommandBuffer,
    copy: TextureBlitCopy,
    plan: PanTilePlan,
    targetKey: EscapeCacheKey,
    scale: Double
  ) {
    let source = escapeTextures[activeTextureIndex]
    let destinationIndex = 1 - activeTextureIndex
    let destination = escapeTextures[destinationIndex]

    encodeBlitCopy(into: commandBuffer, from: source, to: destination, copy: copy)
    let params = EscapePassParameters(
      centerReal: plan.alignedCenterReal,
      centerImag: plan.alignedCenterImag,
      scale: scale
    )
    encodeEscapePass(into: commandBuffer, target: destination, params: params, scissorRects: plan.dirtyRects)

    activeTextureIndex = destinationIndex
    var updatedKey = targetKey
    updatedKey.centerRealBig = BigFloat(plan.alignedCenterReal, precisionBits: BigFloat.defaultPrecisionBits)
    updatedKey.centerImagBig = BigFloat(plan.alignedCenterImag, precisionBits: BigFloat.defaultPrecisionBits)
    cachedEscapeKey = updatedKey
  }

  func ensureEscapeTextures(width: Int, height: Int) -> Bool {
    if escapeTextures.count == 2 && escapeTextures[0].width == width && escapeTextures[0].height == height {
      return true
    }

    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: .rg32Float,
      width: width,
      height: height,
      mipmapped: false
    )
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .private

    guard
      let first = device.makeTexture(descriptor: descriptor),
      let second = device.makeTexture(descriptor: descriptor)
    else {
      return false
    }

    escapeTextures = [first, second]
    activeTextureIndex = 0
    cachedEscapeKey = nil
    return true
  }

  func encodeBlitCopy(
    into commandBuffer: MTLCommandBuffer,
    from source: MTLTexture,
    to destination: MTLTexture,
    copy: TextureBlitCopy
  ) {
    guard let blit = commandBuffer.makeBlitCommandEncoder() else { return }
    blit.copy(
      from: source,
      sourceSlice: 0,
      sourceLevel: 0,
      sourceOrigin: MTLOrigin(x: copy.sourceX, y: copy.sourceY, z: 0),
      sourceSize: MTLSize(width: copy.width, height: copy.height, depth: 1),
      to: destination,
      destinationSlice: 0,
      destinationLevel: 0,
      destinationOrigin: MTLOrigin(x: copy.destX, y: copy.destY, z: 0)
    )
    blit.endEncoding()
  }

  func encodeEscapePass(
    into commandBuffer: MTLCommandBuffer,
    target: MTLTexture,
    params: EscapePassParameters,
    scissorRects: [PixelRect]?
  ) {
    let pass = MTLRenderPassDescriptor()
    pass.colorAttachments[0].texture = target
    pass.colorAttachments[0].loadAction = scissorRects == nil ? .dontCare : .load
    pass.colorAttachments[0].storeAction = .store

    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return }
    var uniforms = makeEscapeUniforms(
      params: params,
      drawableWidth: Double(target.width),
      drawableHeight: Double(target.height)
    )
    encoder.setRenderPipelineState(escapePipelineState)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<EscapeShaderUniforms>.stride, index: 0)

    if let rects = scissorRects {
      for rect in rects {
        encoder.setScissorRect(MTLScissorRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height))
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
      }
    } else {
      encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    encoder.endEncoding()
  }

  func encodeColorPass(
    into commandBuffer: MTLCommandBuffer,
    renderPass: MTLRenderPassDescriptor,
    escapeTexture: MTLTexture,
    drawableSize: CGSize,
    preview: PreviewTransform
  ) {
    guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPass) else { return }
    var uniforms = makeColorUniforms(
      drawableWidth: Float(drawableSize.width),
      drawableHeight: Float(drawableSize.height),
      preview: preview
    )
    encoder.setRenderPipelineState(colorPipelineState)
    encoder.setFragmentTexture(escapeTexture, index: 0)
    encoder.setFragmentBytes(&uniforms, length: MemoryLayout<ColorShaderUniforms>.stride, index: 0)
    encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    encoder.endEncoding()
  }

  private func makeEscapeUniforms(
    params: EscapePassParameters,
    drawableWidth: Double,
    drawableHeight: Double
  ) -> EscapeShaderUniforms {
    let centerRe = params.centerReal.float32Pair
    let centerIm = params.centerImag.float32Pair
    let scalePair = DoubleFloat(params.scale).float32Pair
    let juliaRe = snapshot.juliaRealBig.doubleFloatValue.float32Pair
    let juliaIm = snapshot.juliaImagBig.doubleFloatValue.float32Pair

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

  func makeColorUniforms(
    drawableWidth: Float,
    drawableHeight: Float,
    preview: PreviewTransform
  ) -> ColorShaderUniforms {
    let palette = snapshot.palette.activePalette
    let interior = snapshot.palette.resolvedInteriorColor
    return ColorShaderUniforms(
      paletteOffset: Float(snapshot.palette.offset),
      paletteDensity: Float(snapshot.palette.density),
      isSmoothColoring: snapshot.palette.coloringMode == .smooth ? 1 : 0,
      hasPreviewTransform: preview.mode,
      previewScale: preview.scale,
      previewOffsetX: preview.offsetX,
      previewOffsetY: preview.offsetY,
      drawableWidth: drawableWidth,
      drawableHeight: drawableHeight,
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
  }

  private static func simdColor(_ color: FractalisCore.RGBColor) -> SIMD4<Float> {
    SIMD4<Float>(Float(color.r), Float(color.g), Float(color.b), 1.0)
  }

  func scheduleSharpeningIndicator() {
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

  func clearSharpeningIndicator() {
    sharpeningDelayTask?.cancel()
    sharpeningDelayTask = nil
    if sharpeningIndicatorVisible {
      sharpeningIndicatorVisible = false
      onSharpeningChanged?(false)
    }
  }

  func handleFrameCompleted(durationMs: Double, wasIncrementalPan: Bool) {
    if !snapshot.viewport.isDeepZoom {
      resolutionPolicy.recordPassDuration(durationMs, wasIncrementalPan: wasIncrementalPan)
    }
    if inFlightDeepKey == nil {
      clearSharpeningIndicator()
    }
  }
}
