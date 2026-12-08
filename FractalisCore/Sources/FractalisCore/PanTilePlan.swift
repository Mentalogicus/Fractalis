import Foundation

public struct PixelRect: Equatable, Sendable {
  public let x: Int
  public let y: Int
  public let width: Int
  public let height: Int

  public init(x: Int, y: Int, width: Int, height: Int) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }

  public var area: Int {
    max(0, width) * max(0, height)
  }
}

public struct TextureBlitCopy: Equatable, Sendable {
  public let sourceX: Int
  public let sourceY: Int
  public let destX: Int
  public let destY: Int
  public let width: Int
  public let height: Int

  public init(sourceX: Int, sourceY: Int, destX: Int, destY: Int, width: Int, height: Int) {
    self.sourceX = sourceX
    self.sourceY = sourceY
    self.destX = destX
    self.destY = destY
    self.width = width
    self.height = height
  }

  public var area: Int {
    max(0, width) * max(0, height)
  }
}

public struct PanTileRequest: Equatable, Sendable {
  public let width: Int
  public let height: Int
  public let cachedCenterReal: DoubleFloat
  public let cachedCenterImag: DoubleFloat
  public let targetCenterReal: DoubleFloat
  public let targetCenterImag: DoubleFloat
  public let scale: Double

  public init(
    width: Int,
    height: Int,
    cachedCenterReal: DoubleFloat,
    cachedCenterImag: DoubleFloat,
    targetCenterReal: DoubleFloat,
    targetCenterImag: DoubleFloat,
    scale: Double
  ) {
    self.width = width
    self.height = height
    self.cachedCenterReal = cachedCenterReal
    self.cachedCenterImag = cachedCenterImag
    self.targetCenterReal = targetCenterReal
    self.targetCenterImag = targetCenterImag
    self.scale = scale
  }
}

/// Describes how to update a cached escape-time texture after an integer-pixel pan shift
/// (`+shiftX` moves existing pixels right; `+shiftY` moves existing pixels down).
public struct PanTilePlan: Equatable, Sendable {
  public let blitCopy: TextureBlitCopy?
  public let dirtyRects: [PixelRect]
  public let alignedCenterReal: DoubleFloat
  public let alignedCenterImag: DoubleFloat

  public var isNoOp: Bool {
    blitCopy == nil && dirtyRects.isEmpty
  }

  public var isFullRedraw: Bool {
    blitCopy == nil && !dirtyRects.isEmpty
  }

  public init(
    blitCopy: TextureBlitCopy?,
    dirtyRects: [PixelRect],
    alignedCenterReal: DoubleFloat,
    alignedCenterImag: DoubleFloat
  ) {
    self.blitCopy = blitCopy
    self.dirtyRects = dirtyRects
    self.alignedCenterReal = alignedCenterReal
    self.alignedCenterImag = alignedCenterImag
  }

  /// Computes an exact pixel-grid partition for panning from `cachedCenter` toward `targetCenter`
  /// at a fixed `scale` (complex units per texture pixel).
  public static func plan(for request: PanTileRequest) -> PanTilePlan {
    guard request.width > 0, request.height > 0, request.scale.isFinite, request.scale > 0 else {
      return fullRedraw(for: request)
    }

    let deltaRe = request.targetCenterReal.difference(from: request.cachedCenterReal)
    let deltaIm = request.targetCenterImag.difference(from: request.cachedCenterImag)
    let rawShiftX = -deltaRe / request.scale
    let rawShiftY = deltaIm / request.scale

    guard
      rawShiftX.isFinite,
      rawShiftY.isFinite,
      abs(rawShiftX) < Double(request.width),
      abs(rawShiftY) < Double(request.height)
    else {
      return fullRedraw(for: request)
    }

    let shiftX = Int(rawShiftX.rounded())
    let shiftY = Int(rawShiftY.rounded())
    if abs(shiftX) >= request.width || abs(shiftY) >= request.height {
      return fullRedraw(for: request)
    }

    if shiftX == 0 && shiftY == 0 {
      return PanTilePlan(
        blitCopy: nil,
        dirtyRects: [],
        alignedCenterReal: request.cachedCenterReal,
        alignedCenterImag: request.cachedCenterImag
      )
    }

    return incrementalPartition(for: request, shiftX: shiftX, shiftY: shiftY)
  }

  private static func fullRedraw(for request: PanTileRequest) -> PanTilePlan {
    let rects =
      request.width > 0 && request.height > 0
      ? [PixelRect(x: 0, y: 0, width: request.width, height: request.height)]
      : []
    return PanTilePlan(
      blitCopy: nil,
      dirtyRects: rects,
      alignedCenterReal: request.targetCenterReal,
      alignedCenterImag: request.targetCenterImag
    )
  }

  private static func incrementalPartition(
    for request: PanTileRequest,
    shiftX: Int,
    shiftY: Int
  ) -> PanTilePlan {
    let alignedReal = request.cachedCenterReal.adding(-Double(shiftX) * request.scale)
    let alignedImag = request.cachedCenterImag.adding(Double(shiftY) * request.scale)
    let (blit, dirty) = Self.partitionRects(
      width: request.width,
      height: request.height,
      shiftX: shiftX,
      shiftY: shiftY
    )
    return PanTilePlan(
      blitCopy: blit,
      dirtyRects: dirty,
      alignedCenterReal: alignedReal,
      alignedCenterImag: alignedImag
    )
  }

  static func partitionRects(
    width: Int,
    height: Int,
    shiftX: Int,
    shiftY: Int
  ) -> (TextureBlitCopy, [PixelRect]) {
    let copyWidth = width - abs(shiftX)
    let copyHeight = height - abs(shiftY)
    let sourceX = shiftX >= 0 ? 0 : -shiftX
    let sourceY = shiftY >= 0 ? 0 : -shiftY
    let destX = shiftX >= 0 ? shiftX : 0
    let destY = shiftY >= 0 ? shiftY : 0

    let blit = TextureBlitCopy(
      sourceX: sourceX,
      sourceY: sourceY,
      destX: destX,
      destY: destY,
      width: copyWidth,
      height: copyHeight
    )

    var dirty: [PixelRect] = []
    if shiftY > 0 {
      dirty.append(PixelRect(x: 0, y: 0, width: width, height: shiftY))
    } else if shiftY < 0 {
      dirty.append(PixelRect(x: 0, y: height + shiftY, width: width, height: -shiftY))
    }

    if shiftX > 0 {
      dirty.append(PixelRect(x: 0, y: destY, width: shiftX, height: copyHeight))
    } else if shiftX < 0 {
      dirty.append(PixelRect(x: width + shiftX, y: destY, width: -shiftX, height: copyHeight))
    }

    return (blit, dirty)
  }
}

public struct DeepPanTileRequest: Equatable, Sendable {
  public let width: Int
  public let height: Int
  public let cachedCenterReal: BigFloat
  public let cachedCenterImag: BigFloat
  public let targetCenterReal: BigFloat
  public let targetCenterImag: BigFloat
  public let scaleBig: BigFloat
  public let scaleExp: FloatExp
  public let precisionBits: Int

  public init(
    width: Int,
    height: Int,
    cachedCenterReal: BigFloat,
    cachedCenterImag: BigFloat,
    targetCenterReal: BigFloat,
    targetCenterImag: BigFloat,
    scaleBig: BigFloat,
    scaleExp: FloatExp,
    precisionBits: Int
  ) {
    self.width = width
    self.height = height
    self.cachedCenterReal = cachedCenterReal
    self.cachedCenterImag = cachedCenterImag
    self.targetCenterReal = targetCenterReal
    self.targetCenterImag = targetCenterImag
    self.scaleBig = scaleBig
    self.scaleExp = scaleExp
    self.precisionBits = precisionBits
  }
}

/// Arbitrary-precision equivalent of `PanTilePlan` supporting live incremental GPU pan-strip
/// caching at arbitrary zoom depths (`1e11x` to `1e1000x+`) without underflowing `Double`.
public struct DeepPanTilePlan: Equatable, Sendable {
  public let blitCopy: TextureBlitCopy?
  public let dirtyRects: [PixelRect]
  public let alignedCenterReal: BigFloat
  public let alignedCenterImag: BigFloat

  public var isNoOp: Bool {
    blitCopy == nil && dirtyRects.isEmpty
  }

  public var isFullRedraw: Bool {
    blitCopy == nil && !dirtyRects.isEmpty
  }

  public init(
    blitCopy: TextureBlitCopy?,
    dirtyRects: [PixelRect],
    alignedCenterReal: BigFloat,
    alignedCenterImag: BigFloat
  ) {
    self.blitCopy = blitCopy
    self.dirtyRects = dirtyRects
    self.alignedCenterReal = alignedCenterReal
    self.alignedCenterImag = alignedCenterImag
  }

  public static func plan(for request: DeepPanTileRequest) -> DeepPanTilePlan {
    guard request.width > 0, request.height > 0, request.scaleExp.mantissa > 0 else {
      return fullRedraw(for: request)
    }

    let bits = request.precisionBits
    let deltaRe = request.targetCenterReal.subtracting(request.cachedCenterReal, precisionBits: bits).floatExpValue
    let deltaIm = request.targetCenterImag.subtracting(request.cachedCenterImag, precisionBits: bits).floatExpValue
    let rawShiftX = -(deltaRe / request.scaleExp).doubleValue
    let rawShiftY = (deltaIm / request.scaleExp).doubleValue

    guard
      rawShiftX.isFinite,
      rawShiftY.isFinite,
      abs(rawShiftX) < Double(request.width),
      abs(rawShiftY) < Double(request.height)
    else {
      return fullRedraw(for: request)
    }

    let shiftX = Int(rawShiftX.rounded())
    let shiftY = Int(rawShiftY.rounded())
    if abs(shiftX) >= request.width || abs(shiftY) >= request.height {
      return fullRedraw(for: request)
    }

    if shiftX == 0 && shiftY == 0 {
      return DeepPanTilePlan(
        blitCopy: nil,
        dirtyRects: [],
        alignedCenterReal: request.cachedCenterReal,
        alignedCenterImag: request.cachedCenterImag
      )
    }

    let offsetRe = request.scaleBig.multiplied(by: BigFloat(-shiftX, precisionBits: bits), precisionBits: bits)
    let offsetIm = request.scaleBig.multiplied(by: BigFloat(shiftY, precisionBits: bits), precisionBits: bits)
    let alignedReal = request.cachedCenterReal.adding(offsetRe, precisionBits: bits)
    let alignedImag = request.cachedCenterImag.adding(offsetIm, precisionBits: bits)
    let (blit, dirty) = PanTilePlan.partitionRects(
      width: request.width,
      height: request.height,
      shiftX: shiftX,
      shiftY: shiftY
    )

    return DeepPanTilePlan(
      blitCopy: blit,
      dirtyRects: dirty,
      alignedCenterReal: alignedReal,
      alignedCenterImag: alignedImag
    )
  }

  private static func fullRedraw(for request: DeepPanTileRequest) -> DeepPanTilePlan {
    let rects =
      request.width > 0 && request.height > 0
      ? [PixelRect(x: 0, y: 0, width: request.width, height: request.height)]
      : []
    return DeepPanTilePlan(
      blitCopy: nil,
      dirtyRects: rects,
      alignedCenterReal: request.targetCenterReal,
      alignedCenterImag: request.targetCenterImag
    )
  }
}

/// Manages `0.5x` interactive downscaling with gesture latching so pure pans never discard
/// the cached escape-time textures and zoom gestures never oscillate between `0.5x` and `1.0x`.
public struct AdaptiveResolutionPolicy: Equatable, Sendable {
  public static let thresholdMs: Double = 16.0

  public private(set) var isUsingHalfResolution = false
  public private(set) var lastFullPassDurationMs = 0.0

  public init() {}

  public mutating func recordPassDuration(_ durationMs: Double, wasIncrementalPan: Bool) {
    guard !wasIncrementalPan, durationMs.isFinite, durationMs >= 0 else { return }
    lastFullPassDurationMs = durationMs
  }

  @discardableResult
  public mutating func update(isInteracting: Bool, isPurePan: Bool) -> Bool {
    if !isInteracting {
      isUsingHalfResolution = false
    } else if !isUsingHalfResolution && !isPurePan && lastFullPassDurationMs > Self.thresholdMs {
      isUsingHalfResolution = true
    }
    return isUsingHalfResolution
  }
}
