import Foundation
import Testing

@testable import FractalisCore

@Suite("Deep zoom engine: BigFloat, FloatExp, ReferenceOrbit, and deep navigation")
struct DeepZoomTests {
  @Test("FloatExp handles extreme positive and negative powers of ten without underflow or overflow")
  func floatExpArithmetic() {
    #expect(FloatExp.zero.doubleValue == 0.0)
    #expect(FloatExp(0.0) == .zero)
    #expect(FloatExp(.nan) == .zero)

    let lhs = FloatExp(3.0)
    let rhs = FloatExp(4.0)
    #expect(abs((lhs * rhs).doubleValue - 12.0) < 1e-5)
    #expect(abs((lhs / rhs).doubleValue - 0.75) < 1e-5)
    #expect(abs(lhs.multiplied(by: 2.5).doubleValue - 7.5) < 1e-5)
    #expect(abs(lhs.divided(by: 2.0).doubleValue - 1.5) < 1e-5)
    #expect(lhs.divided(by: 0.0) == .zero)
    #expect((FloatExp.zero * lhs) == .zero)
    #expect((lhs / FloatExp.zero) == .zero)

    // 10^-1000 * 10^+1000 == 1.0 even though Double underflows at 1e-308
    let tiny = FloatExp.powerOfTen(-1000.0)
    let huge = FloatExp.powerOfTen(1000.0)
    #expect(tiny.mantissa > 0)
    #expect(tiny.exponent < -3300)
    #expect(huge.exponent > 3300)
    let product = tiny * huge
    #expect(abs(product.doubleValue - 1.0) < 1e-4)
  }

  @Test("BigFloat arithmetic, reciprocal, division, comparison, and precision sizing are accurate")
  func bigFloatArithmetic() {
    #expect(BigFloat.requiredPrecisionBits(forLog10Zoom: 0) == 128)
    #expect(BigFloat.requiredPrecisionBits(forLog10Zoom: 12) == 128)
    #expect(BigFloat.requiredPrecisionBits(forLog10Zoom: 100) >= 384)
    #expect(BigFloat.requiredPrecisionBits(forLog10Zoom: 1000) >= 3392)

    let lhs = BigFloat(1.5, precisionBits: 256)
    let rhs = BigFloat(-0.25, precisionBits: 256)
    #expect(abs(lhs.adding(rhs).doubleValue - 1.25) < 1e-15)
    #expect(abs(lhs.subtracting(rhs).doubleValue - 1.75) < 1e-15)
    #expect(abs(lhs.multiplied(by: rhs).doubleValue - (-0.375)) < 1e-15)
    #expect(abs(lhs.squared().doubleValue - 2.25) < 1e-15)
    #expect(abs(lhs.scaledByPowerOfTwo(3).doubleValue - 12.0) < 1e-15)
    #expect(rhs.magnitude == BigFloat(0.25, precisionBits: 256))
    #expect(rhs.negated == BigFloat(0.25, precisionBits: 256))
    #expect(rhs < lhs)
    #expect(BigFloat.zero < lhs)
    #expect(rhs < BigFloat.zero)
    #expect(BigFloat.zero.adding(lhs) == lhs)
    #expect(lhs.subtracting(lhs) == .zero)
    #expect(BigFloat(0).isZero)
    #expect(BigFloat(-42).doubleValue == -42.0)
    #expect(BigFloat(.nan).isZero)

    // Division & reciprocal at 256-bit precision: 1 / 3 * 3 == 1
    let one = BigFloat(1, precisionBits: 256)
    let three = BigFloat(3, precisionBits: 256)
    let third = one.divided(by: three, precisionBits: 256)
    let check = third.multiplied(by: three, precisionBits: 256)
    let err = check.subtracting(one, precisionBits: 256).magnitude.doubleValue
    #expect(err < 1e-70)
    #expect(one.divided(by: .zero) == .zero)

    // DoubleFloat hi+lo exact projection round-trip
    let df = DoubleFloat(-0.7436438870371587).adding(1.234e-17)
    let bf = BigFloat(df, precisionBits: 192)
    let back = bf.doubleFloatValue
    #expect(abs(back.difference(from: df)) < 1e-25)

    // Hashing & Set compatibility
    let set: Set<BigFloat> = [lhs, lhs.withPrecision(bits: 128), rhs, .zero]
    #expect(set.contains(lhs))
    #expect(set.contains(.zero))
  }

  @Test("BigFloat decimal parsing and formatting round-trip 120-digit coordinates losslessly")
  func bigFloatDecimalRoundTrip() {
    let deepReStr =
      "-0.743643887037158704752191506114774123456789012345678901234567890"
      + "123456789012345678901234567890123456789012345678901234567"
    let bits = BigFloat.requiredPrecisionBits(forLog10Zoom: 125.0)
    let parsed = BigFloat(decimalString: deepReStr, precisionBits: bits)
    #expect(parsed != nil)

    let formatted = parsed?.toDecimalString(fractionalDigits: 120)
    #expect(formatted == deepReStr)

    // Scientific notation and edge cases
    let sci = BigFloat(decimalString: "1.5e-120", precisionBits: 512)
    #expect(sci != nil)
    #expect(sci?.floatExpValue.exponent ?? 0 < -390)
    #expect(BigFloat(decimalString: "+0.0000") == .zero)
    #expect(BigFloat(decimalString: "") == nil)
    #expect(BigFloat(decimalString: "1.2.3") == nil)
    #expect(BigFloat(decimalString: "not-a-number") == nil)
    #expect(BigFloat.zero.toDecimalString(fractionalDigits: 0, includePlusSign: true) == "+0")
    #expect(BigFloat.zero.toDecimalString(fractionalDigits: 4, includePlusSign: true) == "+0.0000")
    #expect(BigFloat(1.6).toDecimalString(fractionalDigits: 0) == "2")
  }

  @Test("ReferenceOrbit traces Mandelbrot, Julia, interior probes, and respects cancellation")
  func referenceOrbitComputation() {
    // 1. Mandelbrot origin never escapes
    let originReq = ReferenceOrbitRequest(
      fractal: .mandelbrot,
      centerReal: .zero,
      centerImag: .zero,
      juliaReal: .zero,
      juliaImag: .zero,
      scalePerPixel: BigFloat(1e-14, precisionBits: 128),
      viewportSize: Size2D(width: 400, height: 400),
      maxIterations: 300,
      precisionBits: 128
    )
    let originOrbit = ReferenceOrbit.compute(request: originReq)
    #expect(originOrbit != nil)
    #expect(originOrbit?.escaped == false)
    #expect(originOrbit?.length == 301)

    // 2. Mandelbrot center slightly outside cardioid with probe reaching inside cardioid
    let edgeReq = ReferenceOrbitRequest(
      fractal: .mandelbrot,
      centerReal: BigFloat(0.42, precisionBits: 128),
      centerImag: .zero,
      juliaReal: .zero,
      juliaImag: .zero,
      scalePerPixel: BigFloat(0.004, precisionBits: 128),
      viewportSize: Size2D(width: 400, height: 400),
      maxIterations: 200,
      precisionBits: 128
    )
    let edgeOrbit = ReferenceOrbit.compute(request: edgeReq)
    #expect(edgeOrbit != nil)
    #expect((edgeOrbit?.length ?? 0) > 20)

    // 3. Julia reference orbit at Seahorse Spiral
    let juliaReq = ReferenceOrbitRequest(
      fractal: .julia,
      centerReal: .zero,
      centerImag: .zero,
      juliaReal: BigFloat(-0.745, precisionBits: 128),
      juliaImag: BigFloat(0.186, precisionBits: 128),
      scalePerPixel: BigFloat(1e-14, precisionBits: 128),
      viewportSize: Size2D(width: 400, height: 400),
      maxIterations: 256,
      precisionBits: 128
    )
    let juliaOrbit = ReferenceOrbit.compute(request: juliaReq)
    #expect(juliaOrbit != nil)
    #expect(juliaOrbit?.fractal == .julia)
    #expect((juliaOrbit?.length ?? 0) >= 1)

    // 4. Immediate cancellation returns nil
    let cancelled = ReferenceOrbit.compute(request: originReq, shouldCancel: { true })
    #expect(cancelled == nil)
  }

  @Test("Auto iterations, manual snapping, and deep pan/zoom work accurately at 1e100x and 1e1000x")
  func deepNavigationAndIterations() {
    #expect(FractalMath.computeAutoIterations(log10Zoom: 0.0) == 200)
    #expect(FractalMath.computeAutoIterations(log10Zoom: 10.0) == 2_000)
    #expect(FractalMath.computeAutoIterations(log10Zoom: 100.0) == 18_200)
    #expect(FractalMath.computeAutoIterations(log10Zoom: 1000.0) == 180_200)
    #expect(FractalMath.computeAutoIterations(log10Zoom: 3000.0) == 500_000)

    #expect(FractalMath.snapManualIterations(53) == 50)
    #expect(FractalMath.snapManualIterations(987) == 990)
    #expect(FractalMath.snapManualIterations(2_340) == 2_350)
    #expect(FractalMath.snapManualIterations(42_300) == 42_500)
    #expect(FractalMath.snapManualIterations(253_000) == 255_000)
    #expect(FractalMath.snapManualIterations(2_000_000) == 1_000_000)

    // Pan & zoom at 1e1000x preserves sub-10^-1000 precision!
    let deepBits = BigFloat.requiredPrecisionBits(forLog10Zoom: 1000.0)
    let deepStart = ViewportState(
      centerRealBig: BigFloat(-0.7436438870371587, precisionBits: deepBits),
      centerImagBig: BigFloat(0.13182590420533, precisionBits: deepBits),
      log10Zoom: 1000.0
    )
    #expect(deepStart.isDeepZoom)
    #expect(deepStart.usesScaledPerturbation)

    let size = Size2D(width: 600, height: 600)
    let panned = FractalMath.pannedViewport(from: deepStart, deltaX: 100, deltaY: -50, viewportSize: size)
    #expect(panned != deepStart)
    let deltaRe = panned.centerRealBig.subtracting(deepStart.centerRealBig, precisionBits: deepBits).floatExpValue
    let expectedScale = FractalMath.unitsPerPointFloatExp(viewportSize: size, log10Zoom: 1000.0)
    let ratio = (deltaRe / expectedScale).doubleValue
    #expect(abs(ratio - (-100.0)) < 0.01)

    let zoomed = FractalMath.zoomedViewport(
      from: deepStart,
      factor: 10.0,
      anchor: Point2D(x: 450, y: 150),
      viewportSize: size
    )
    #expect(!zoomed.hitMaxZoomLimit)
    #expect(abs(zoomed.viewport.log10Zoom - 1001.0) < 1e-12)
    #expect(zoomed.viewport.centerRealBig != deepStart.centerRealBig)
  }

  @Test("Coordinate previews, full clipboard Copy/Paste, and deep Julia transfer preserve precision")
  func copyPasteAndDeepJuliaTransfer() throws {
    let deepBits = BigFloat.requiredPrecisionBits(forLog10Zoom: 120.146128)
    let deepRe = try #require(
      BigFloat(
        decimalString: "-0.7436438870371587047521915061147741234567890123456789",
        precisionBits: deepBits
      )
    )
    let deepIm = try #require(
      BigFloat(
        decimalString: "+0.1318259042053300012345678901234567890123456789012345",
        precisionBits: deepBits
      )
    )
    let deepView = ViewportState(centerRealBig: deepRe, centerImagBig: deepIm, log10Zoom: 120.146128)

    let previewRe = FractalMath.formatCoordinatePreview(deepView.centerRealBig, log10Zoom: deepView.log10Zoom)
    #expect(previewRe.hasPrefix("-0.74364388703715"))
    #expect(previewRe.hasSuffix("… (124d)"))

    let clipboard = FractalMath.formatClipboardString(viewport: deepView)
    #expect(clipboard.contains("Zoom: 1.4e120×"))

    var engine = ExplorerEngine()
    let didPaste = engine.pasteViewportCoordinates(from: clipboard)
    #expect(didPaste)
    #expect(engine.state.canStepBack)
    #expect(abs(engine.state.mandelbrotView.log10Zoom - 120.146128) < 0.05)
    #expect(
      engine.state.mandelbrotView.centerRealBig.toDecimalString(fractionalDigits: 48)
        == deepRe.toDecimalString(fractionalDigits: 48)
    )

    engine.exploreJuliaHere()
    #expect(engine.state.activeFractal == .julia)
    #expect(
      engine.state.juliaRealBig.toDecimalString(fractionalDigits: 48)
        == deepRe.toDecimalString(fractionalDigits: 48)
    )

    let beforeInvalid = engine.state.activeViewport
    let didPasteInvalid = engine.pasteViewportCoordinates(from: "not valid")
    #expect(!didPasteInvalid)
    #expect(engine.state.activeViewport == beforeInvalid)
  }

  @Test("Persistence round-trips 1e450x deep coordinates and decodes legacy JSON seamlessly")
  func deepAndLegacyPersistence() throws {
    let deepBits = BigFloat.requiredPrecisionBits(forLog10Zoom: 450.4)
    let deepRe = try #require(
      BigFloat(
        decimalString: "-0.7436438870371587047521915061147741234567890123456789",
        precisionBits: deepBits
      )
    )
    let deepIm = try #require(
      BigFloat(
        decimalString: "+0.1318259042053300012345678901234567890123456789012345",
        precisionBits: deepBits
      )
    )

    let tempDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("fractalis-deep-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tempDir) }
    let store = ExplorerStateStore(fileURL: tempDir.appendingPathComponent("explorer-state.json"))

    let ultraView = ViewportState(centerRealBig: deepRe, centerImagBig: deepIm, log10Zoom: 450.4)
    let ultraState = ExplorerState(
      activeFractal: .mandelbrot,
      mandelbrotView: ultraView,
      juliaRealBig: deepRe,
      juliaImagBig: deepIm
    )
    try store.save(ultraState)
    let loadedUltra = store.load()
    #expect(abs(loadedUltra.mandelbrotView.log10Zoom - 450.4) < 1e-12)
    #expect(
      loadedUltra.mandelbrotView.centerRealBig.toDecimalString(fractionalDigits: 48)
        == deepRe.toDecimalString(fractionalDigits: 48)
    )

    let legacyJSON = """
      {
        "activeFractal": "mandelbrot",
        "mandelbrotView": {
          "centerReal": { "hi": -0.7436438, "lo": 0.0 },
          "centerImag": { "hi": 0.1318259, "lo": 0.0 },
          "zoom": 4280.0
        },
        "juliaView": {
          "centerReal": { "hi": 0.0, "lo": 0.0 },
          "centerImag": { "hi": 0.0, "lo": 0.0 },
          "zoom": 1.0
        },
        "mandelbrotHistory": [],
        "juliaHistory": [],
        "iterationMode": "auto",
        "manualIterations": 256,
        "juliaReal": -0.745,
        "juliaImag": 0.186,
        "isControlsOpen": false
      }
      """
    let decodedLegacy = try JSONDecoder().decode(ExplorerState.self, from: Data(legacyJSON.utf8))
    #expect(abs(decodedLegacy.mandelbrotView.centerReal.doubleValue - (-0.7436438)) < 1e-9)
    #expect(abs(decodedLegacy.mandelbrotView.zoom - 4280.0) < 1e-6)
    #expect(decodedLegacy.juliaReal == -0.745)
    #expect(decodedLegacy.juliaImag == 0.186)
  }
}
