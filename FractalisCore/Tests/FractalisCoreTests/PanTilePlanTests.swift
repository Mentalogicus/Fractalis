import Foundation
import Testing

@testable import FractalisCore

@Suite("Incremental pan tile caching")
struct PanTilePlanTests {
  @Test("Sub-half-pixel pan is a no-op and preserves cached center")
  func subPixelNoOp() {
    let cachedRe = DoubleFloat(-0.5)
    let cachedIm = DoubleFloat(0.0)
    let scale = 0.01

    let plan = PanTilePlan.plan(
      for: PanTileRequest(
        width: 100,
        height: 80,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe.adding(-0.4 * scale),
        targetCenterImag: cachedIm.adding(0.3 * scale),
        scale: scale
      )
    )

    #expect(plan.isNoOp)
    #expect(!plan.isFullRedraw)
    #expect(plan.alignedCenterReal == cachedRe)
    #expect(plan.alignedCenterImag == cachedIm)
  }

  @Test("Cardinal pans produce one exact border strip and exact blit region")
  func cardinalDirections() {
    let width = 120
    let height = 80
    let scale = 0.01
    let cachedRe = DoubleFloat(-0.5)
    let cachedIm = DoubleFloat(0.2)

    let rightPlan = PanTilePlan.plan(
      for: PanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe.adding(-10.0 * scale),
        targetCenterImag: cachedIm,
        scale: scale
      )
    )
    #expect(rightPlan.blitCopy == TextureBlitCopy(sourceX: 0, sourceY: 0, destX: 10, destY: 0, width: 110, height: 80))
    #expect(rightPlan.dirtyRects == [PixelRect(x: 0, y: 0, width: 10, height: 80)])

    let leftPlan = PanTilePlan.plan(
      for: PanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe.adding(12.0 * scale),
        targetCenterImag: cachedIm,
        scale: scale
      )
    )
    #expect(leftPlan.blitCopy == TextureBlitCopy(sourceX: 12, sourceY: 0, destX: 0, destY: 0, width: 108, height: 80))
    #expect(leftPlan.dirtyRects == [PixelRect(x: 108, y: 0, width: 12, height: 80)])

    let downPlan = PanTilePlan.plan(
      for: PanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe,
        targetCenterImag: cachedIm.adding(8.0 * scale),
        scale: scale
      )
    )
    #expect(downPlan.blitCopy == TextureBlitCopy(sourceX: 0, sourceY: 0, destX: 0, destY: 8, width: 120, height: 72))
    #expect(downPlan.dirtyRects == [PixelRect(x: 0, y: 0, width: 120, height: 8)])

    let upPlan = PanTilePlan.plan(
      for: PanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe,
        targetCenterImag: cachedIm.adding(-15.0 * scale),
        scale: scale
      )
    )
    #expect(upPlan.blitCopy == TextureBlitCopy(sourceX: 0, sourceY: 15, destX: 0, destY: 0, width: 120, height: 65))
    #expect(upPlan.dirtyRects == [PixelRect(x: 0, y: 65, width: 120, height: 15)])
  }

  @Test("Diagonal pans partition the screen into exact disjoint blit + 2 strips with zero overlap")
  func diagonalExactPartition() {
    let width = 60
    let height = 40
    let scale = 0.005
    let cachedRe = DoubleFloat(-0.7436438)
    let cachedIm = DoubleFloat(0.1318259)

    let shifts: [(Int, Int)] = [(7, 5), (-9, 6), (11, -4), (-8, -10)]
    for (sx, sy) in shifts {
      let plan = PanTilePlan.plan(
        for: PanTileRequest(
          width: width,
          height: height,
          cachedCenterReal: cachedRe,
          cachedCenterImag: cachedIm,
          targetCenterReal: cachedRe.adding(-Double(sx) * scale),
          targetCenterImag: cachedIm.adding(Double(sy) * scale),
          scale: scale
        )
      )

      guard let blit = plan.blitCopy else {
        Issue.record("Expected blitCopy for shift (\(sx), \(sy))")
        continue
      }
      #expect(plan.dirtyRects.count == 2)

      var coverage = Array(repeating: 0, count: width * height)
      for y in blit.destY..<(blit.destY + blit.height) {
        for x in blit.destX..<(blit.destX + blit.width) {
          coverage[y * width + x] += 1
        }
      }
      for rect in plan.dirtyRects {
        for y in rect.y..<(rect.y + rect.height) {
          for x in rect.x..<(rect.x + rect.width) {
            coverage[y * width + x] += 1
          }
        }
      }
      #expect(coverage.allSatisfy { $0 == 1 })
      #expect(blit.area + plan.dirtyRects.reduce(0) { $0 + $1.area } == width * height)
    }
  }

  @Test("Blitted pixels map to the exact same complex coordinates even at 1e12x deep zoom")
  func deepZoomCoordinateEquivalence() {
    let width = 1000
    let height = 800
    let zoom = 1e12
    let scale = FractalMath.unitsPerPoint(
      viewportSize: Size2D(width: Double(width), height: Double(height)), zoom: zoom)
    let cachedRe = DoubleFloat(-0.7436438870371587)
    let cachedIm = DoubleFloat(0.13182590420531197)

    let plan = PanTilePlan.plan(
      for: PanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe.adding(-14.3 * scale),
        targetCenterImag: cachedIm.adding(-9.4 * scale),
        scale: scale
      )
    )

    guard let blit = plan.blitCopy else {
      Issue.record("Expected incremental blit plan at 1e12x zoom")
      return
    }

    let oldRe = cachedRe.adding((Double(blit.sourceX) - Double(width) * 0.5) * scale)
    let newRe = plan.alignedCenterReal.adding((Double(blit.destX) - Double(width) * 0.5) * scale)
    let oldIm = cachedIm.adding((Double(height) * 0.5 - Double(blit.sourceY)) * scale)
    let newIm = plan.alignedCenterImag.adding((Double(height) * 0.5 - Double(blit.destY)) * scale)

    #expect(abs(newRe.difference(from: oldRe)) < scale * 1e-6)
    #expect(abs(newIm.difference(from: oldIm)) < scale * 1e-6)
  }

  @Test("Oversized jumps, boundary rounding, and invalid scales fall back safely to full redraw")
  func fullRedrawFallbacks() {
    let cachedRe = DoubleFloat(-0.5)
    let cachedIm = DoubleFloat(0.0)
    let scale = 0.01

    let bigJump = PanTilePlan.plan(
      for: PanTileRequest(
        width: 100,
        height: 80,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe.adding(-100.0 * scale),
        targetCenterImag: cachedIm,
        scale: scale
      )
    )
    #expect(bigJump.isFullRedraw)
    #expect(bigJump.dirtyRects == [PixelRect(x: 0, y: 0, width: 100, height: 80)])

    let edgeRound = PanTilePlan.plan(
      for: PanTileRequest(
        width: 100,
        height: 80,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe.adding(-99.8 * scale),
        targetCenterImag: cachedIm,
        scale: scale
      )
    )
    #expect(edgeRound.isFullRedraw)
    #expect(edgeRound.blitCopy == nil)

    let badScale = PanTilePlan.plan(
      for: PanTileRequest(
        width: 100,
        height: 80,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: cachedRe,
        targetCenterImag: cachedIm,
        scale: 0.0
      )
    )
    #expect(badScale.isFullRedraw)
  }

  @Test("AdaptiveResolutionPolicy preserves full resolution on pan and latches 0.5x during zoom")
  func adaptiveResolutionPreventsPanCacheThrash() {
    var policy = AdaptiveResolutionPolicy()

    // Heavy deep-zoom full frame (e.g. 2.9e10x, 2,082 iterations) took 35 ms
    policy.recordPassDuration(35.0, wasIncrementalPan: false)
    #expect(policy.lastFullPassDurationMs == 35.0)

    // Starting a pure pan must NOT drop to 0.5x (which would discard the escape cache!)
    #expect(policy.update(isInteracting: true, isPurePan: true) == false)

    // Fast incremental pan frames do not overwrite the full-pass baseline
    policy.recordPassDuration(1.2, wasIncrementalPan: true)
    #expect(policy.lastFullPassDurationMs == 35.0)

    // Starting a pinch-zoom drops to 0.5x once
    #expect(policy.update(isInteracting: true, isPurePan: false) == true)

    // Even when the 0.5x zoom frame finishes quickly (10 ms < 16 ms), it stays latched at 0.5x
    // until the gesture ends instead of oscillating 0.5x <-> 1.0x mid-gesture!
    policy.recordPassDuration(10.0, wasIncrementalPan: false)
    #expect(policy.update(isInteracting: true, isPurePan: false) == true)

    // Lifting fingers immediately restores full 1.0x native Retina resolution
    #expect(policy.update(isInteracting: false, isPurePan: false) == false)
  }

  @Test("DeepPanTilePlan partitions incremental border strips accurately at 1e50x and 1e400x")
  func deepPanTilePlanAccuracy() {
    let width = 1000
    let height = 800
    let log10Zoom = 400.0
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: log10Zoom)
    let size = Size2D(width: Double(width), height: Double(height))
    let scaleBig = FractalMath.unitsPerPointBigFloat(viewportSize: size, log10Zoom: log10Zoom, precisionBits: bits)
    let scaleExp = FractalMath.unitsPerPointFloatExp(viewportSize: size, log10Zoom: log10Zoom)
    let cachedRe = BigFloat(-0.7436438870371587, precisionBits: bits)
    let cachedIm = BigFloat(0.13182590420531197, precisionBits: bits)

    // Pan right by 35.2 px and down by 20.1 px (exposes left & top border strips)
    let targetRe = cachedRe.adding(
      scaleBig.multiplied(by: BigFloat(-35.2, precisionBits: bits), precisionBits: bits),
      precisionBits: bits
    )
    let targetIm = cachedIm.adding(
      scaleBig.multiplied(by: BigFloat(20.1, precisionBits: bits), precisionBits: bits),
      precisionBits: bits
    )

    let plan = DeepPanTilePlan.plan(
      for: DeepPanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: targetRe,
        targetCenterImag: targetIm,
        scaleBig: scaleBig,
        scaleExp: scaleExp,
        precisionBits: bits
      )
    )

    #expect(!plan.isNoOp)
    #expect(!plan.isFullRedraw)
    #expect(plan.blitCopy == TextureBlitCopy(sourceX: 0, sourceY: 0, destX: 35, destY: 20, width: 965, height: 780))
    #expect(
      plan.dirtyRects == [
        PixelRect(x: 0, y: 0, width: 1000, height: 20),
        PixelRect(x: 0, y: 20, width: 35, height: 780),
      ]
    )

    // Verify exact complex-coordinate alignment at 1e400x
    let deltaRe = plan.alignedCenterReal.subtracting(cachedRe, precisionBits: bits).floatExpValue
    let deltaIm = plan.alignedCenterImag.subtracting(cachedIm, precisionBits: bits).floatExpValue
    #expect(abs((deltaRe / scaleExp).doubleValue - (-35.0)) < 1e-4)
    #expect(abs((deltaIm / scaleExp).doubleValue - 20.0) < 1e-4)
  }

  @Test("DeepPanTilePlan handles sub-pixel no-ops, oversized jumps, and invalid scales")
  func deepPanTilePlanFallbacks() {
    let width = 1000
    let height = 800
    let log10Zoom = 50.0
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: log10Zoom)
    let size = Size2D(width: Double(width), height: Double(height))
    let scaleBig = FractalMath.unitsPerPointBigFloat(viewportSize: size, log10Zoom: log10Zoom, precisionBits: bits)
    let scaleExp = FractalMath.unitsPerPointFloatExp(viewportSize: size, log10Zoom: log10Zoom)
    let cachedRe = BigFloat(-0.7436438870371587, precisionBits: bits)
    let cachedIm = BigFloat(0.13182590420531197, precisionBits: bits)

    let microRe = cachedRe.adding(
      scaleBig.multiplied(by: BigFloat(-0.2, precisionBits: bits), precisionBits: bits),
      precisionBits: bits
    )
    let noOp = DeepPanTilePlan.plan(
      for: DeepPanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: microRe,
        targetCenterImag: cachedIm,
        scaleBig: scaleBig,
        scaleExp: scaleExp,
        precisionBits: bits
      )
    )
    #expect(noOp.isNoOp)

    let bigRe = cachedRe.adding(
      scaleBig.multiplied(by: BigFloat(-1200.0, precisionBits: bits), precisionBits: bits),
      precisionBits: bits
    )
    let bigJump = DeepPanTilePlan.plan(
      for: DeepPanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: bigRe,
        targetCenterImag: cachedIm,
        scaleBig: scaleBig,
        scaleExp: scaleExp,
        precisionBits: bits
      )
    )
    #expect(bigJump.isFullRedraw)
    #expect(bigJump.dirtyRects == [PixelRect(x: 0, y: 0, width: width, height: height)])

    let invalidScale = DeepPanTilePlan.plan(
      for: DeepPanTileRequest(
        width: width,
        height: height,
        cachedCenterReal: cachedRe,
        cachedCenterImag: cachedIm,
        targetCenterReal: bigRe,
        targetCenterImag: cachedIm,
        scaleBig: scaleBig,
        scaleExp: .zero,
        precisionBits: bits
      )
    )
    #expect(invalidScale.isFullRedraw)
  }
}
