import FractalisCore
import Metal
import simd

extension FractalMetalRenderer {
  func updateEscapeFieldIfNeeded(
    in commandBuffer: MTLCommandBuffer,
    width: Int,
    height: Int
  ) -> EscapePassOutcome {
    let targetKey = EscapeCacheKey(
      fractal: snapshot.fractal,
      centerReal: snapshot.viewport.centerReal,
      centerImag: snapshot.viewport.centerImag,
      zoom: snapshot.viewport.zoom,
      maxIterations: snapshot.maxIterations,
      juliaReal: snapshot.juliaReal,
      juliaImag: snapshot.juliaImag,
      width: width,
      height: height
    )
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
    updatedKey.centerReal = plan.alignedCenterReal
    updatedKey.centerImag = plan.alignedCenterImag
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

  private func makeEscapeUniforms(
    params: EscapePassParameters,
    drawableWidth: Double,
    drawableHeight: Double
  ) -> EscapeShaderUniforms {
    let centerRe = params.centerReal.float32Pair
    let centerIm = params.centerImag.float32Pair
    let scalePair = DoubleFloat(params.scale).float32Pair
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

  private static func simdColor(_ color: FractalisCore.RGBColor) -> SIMD4<Float> {
    SIMD4<Float>(Float(color.r), Float(color.g), Float(color.b), 1.0)
  }
}
