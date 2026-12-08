import Foundation
import Testing

@testable import FractalisCore

@Suite("FractalMath and DoubleFloat")
struct FractalMathTests {
  @Test("DoubleFloat preserves precision across float32 pair split and tiny deltas")
  func doubleFloatPrecision() {
    let base = DoubleFloat(-0.7436438870371587)
    let split = base.float32Pair
    let reconstructed = Double(split.hi) + Double(split.lo)
    #expect(abs(reconstructed - base.doubleValue) < 1e-13)

    let nudged = base.adding(1e-12)
    let exactDelta = (nudged.hi - base.hi) + (nudged.lo - base.lo)
    #expect(abs(exactDelta - 1e-12) < 1e-20)

    #expect(DoubleFloat(-10.0).clamped(to: -4.0...4.0).doubleValue == -4.0)
    #expect(DoubleFloat(10.0).clamped(to: -4.0...4.0).doubleValue == 4.0)
    #expect(DoubleFloat(0.25).clamped(to: -4.0...4.0).doubleValue == 0.25)
  }

  @Test("Auto iterations formula matches specification examples")
  func autoIterationsFormula() {
    #expect(FractalMath.computeAutoIterations(zoom: 0.25) == 200)
    #expect(FractalMath.computeAutoIterations(zoom: 1.0) == 200)
    #expect(FractalMath.computeAutoIterations(zoom: 1_000.0) == 740)
    #expect(FractalMath.computeAutoIterations(zoom: 1e9) == 1_820)
    #expect(FractalMath.computeAutoIterations(zoom: 1e12) == 2_360)
    #expect(FractalMath.computeAutoIterations(zoom: .nan) == 200)
  }

  @Test("Coordinate mapping spans 3.0 units on shortest axis with 1:1 aspect ratio")
  func coordinateMappingAspectRatio() {
    let size = Size2D(width: 800, height: 600)
    let viewport = ViewportState.defaultMandelbrot

    let topCenter = FractalMath.screenToComplex(point: Point2D(x: 400, y: 0), viewportSize: size, viewport: viewport)
    let bottomCenter = FractalMath.screenToComplex(
      point: Point2D(x: 400, y: 600),
      viewportSize: size,
      viewport: viewport
    )
    let leftCenter = FractalMath.screenToComplex(point: Point2D(x: 0, y: 300), viewportSize: size, viewport: viewport)
    let rightCenter = FractalMath.screenToComplex(
      point: Point2D(x: 800, y: 300),
      viewportSize: size,
      viewport: viewport
    )

    #expect(abs((topCenter.imag - bottomCenter.imag) - 3.0) < 1e-12)
    #expect(abs((rightCenter.real - leftCenter.real) - 4.0) < 1e-12)
  }

  @Test("Zoom around anchor keeps complex coordinate under pointer fixed")
  func zoomAnchoredAtPointer() {
    let size = Size2D(width: 1000, height: 600)
    let anchor = Point2D(x: 720, y: 180)
    let start = ViewportState.defaultMandelbrot

    let before = FractalMath.screenToComplex(point: anchor, viewportSize: size, viewport: start)
    let result = FractalMath.zoomedViewport(from: start, factor: 4.0, anchor: anchor, viewportSize: size)
    let after = FractalMath.screenToComplex(point: anchor, viewportSize: size, viewport: result.viewport)

    #expect(!result.hitMaxZoomLimit)
    #expect(result.viewport.zoom == 4.0)
    #expect(abs(before.real - after.real) < 1e-12)
    #expect(abs(before.imag - after.imag) < 1e-12)
  }

  @Test("Zoom clamps cleanly at min 0.25x and allows unlimited deep zoom beyond 1e12x")
  func zoomClamping() {
    let size = Size2D(width: 600, height: 600)
    let center = Point2D(x: 300, y: 300)

    let low = FractalMath.zoomedViewport(from: .defaultMandelbrot, factor: 0.01, anchor: center, viewportSize: size)
    #expect(low.viewport.zoom == 0.25)
    #expect(!low.hitMaxZoomLimit)

    let atDeep = ViewportState(centerReal: DoubleFloat(-0.5), centerImag: .zero, zoom: 1e12)
    let over = FractalMath.zoomedViewport(from: atDeep, factor: 2.0, anchor: center, viewportSize: size)
    #expect(abs(over.viewport.log10Zoom - (12.0 + log10(2.0))) < 1e-12)
    #expect(!over.hitMaxZoomLimit)

    let invalid = FractalMath.zoomedViewport(from: .defaultMandelbrot, factor: -1.0, anchor: center, viewportSize: size)
    #expect(invalid.viewport == .defaultMandelbrot)
    #expect(!invalid.hitMaxZoomLimit)
    #expect(FractalMath.clampZoom(.infinity) == 1.0)
    #expect(FractalMath.clampJuliaParameter(.nan) == 0.0)
  }

  @Test("Zoom and coordinate formatters match specification rules")
  func formattingRules() {
    #expect(FractalMath.formatZoom(1.0) == "1.0×")
    #expect(FractalMath.formatZoom(42.5) == "42.5×")
    #expect(FractalMath.formatZoom(4_280.0) == "4,280×")
    #expect(FractalMath.formatZoom(125_000.0) == "125,000×")
    #expect(FractalMath.formatZoom(1_000_000.0) == "1.0e6×")
    #expect(FractalMath.formatZoom(1.4e9) == "1.4e9×")
    #expect(FractalMath.formatZoom(log10Zoom: 120.146128) == "1.4e120×")
    #expect(FractalMath.formatZoom(log10Zoom: 1000.568201) == "3.7e1000×")

    #expect(FractalMath.formatCoordinate(-0.5, zoom: 1.0) == "-0.5000")
    #expect(FractalMath.formatCoordinate(0.0, zoom: 1.0) == "+0.0000")
    #expect(FractalMath.formatCoordinate(-0.743643887037, zoom: 1e12) == "-0.743643887037")

    #expect(FractalMath.formatJuliaParameter(-0.745) == "-0.745")
    #expect(FractalMath.formatJuliaParameter(0.186) == "+0.186")
    #expect(FractalMath.formatJuliaParameter(-0.7436438) == "-0.743644")
    #expect(FractalMath.formatJuliaParameter(0.0) == "+0.000")

    let clip = FractalMath.formatClipboardString(viewport: .defaultMandelbrot)
    #expect(clip == "Re: -0.5000, Im: +0.0000, Zoom: 1.0×")
  }

  @Test("Coordinate parser accepts Fractalis format, complex notation, and plain pairs")
  func coordinateParsing() {
    let fractalis = FractalMath.parseCoordinates("Re: -0.7436438, Im: +0.1318259, Zoom: 4,280×")
    #expect(fractalis != nil)
    #expect(abs((fractalis?.real ?? 0) - (-0.7436438)) < 1e-9)
    #expect(abs((fractalis?.imag ?? 0) - 0.1318259) < 1e-9)

    let complex = FractalMath.parseCoordinates("-0.745 + 0.186i")
    #expect(complex == ComplexPoint(real: -0.745, imag: 0.186))

    let negativeComplex = FractalMath.parseCoordinates("-0.391-0.587i")
    #expect(negativeComplex == ComplexPoint(real: -0.391, imag: -0.587))

    let commaPair = FractalMath.parseCoordinates("-0.123, 0.745")
    #expect(commaPair == ComplexPoint(real: -0.123, imag: 0.745))

    let spacePair = FractalMath.parseCoordinates("0.0 1.0")
    #expect(spacePair == ComplexPoint(real: 0.0, imag: 1.0))

    let clamped = FractalMath.parseCoordinates("Re: -9.5, Im: +7.2")
    #expect(clamped == ComplexPoint(real: -2.0, imag: 2.0))

    #expect(FractalMath.parseCoordinates("") == nil)
    #expect(FractalMath.parseCoordinates("hello world") == nil)
    #expect(FractalMath.parseCoordinates("Re: abc, Im: 0.1") == nil)
  }

  @Test("Escape-time reference evaluator and Nebula gradient distinguish interior vs exterior")
  func escapeTimeAndNebulaGradient() {
    // Origin is strictly inside the Mandelbrot set
    let inside = FractalMath.evaluateEscapeTime(fractal: .mandelbrot, real: 0.0, imag: 0.0, maxIterations: 200)
    #expect(inside == nil)
    #expect(FractalMath.nebulaColor(smoothIteration: inside) == FractalMath.interiorColor)

    // Far point escapes quickly with finite smooth nu and non-interior Nebula color
    let outside = FractalMath.evaluateEscapeTime(fractal: .mandelbrot, real: 2.0, imag: 2.0, maxIterations: 200)
    #expect(outside != nil)
    let color = FractalMath.nebulaColor(smoothIteration: outside)
    #expect(color != FractalMath.interiorColor)
    #expect(color.r >= 0.0 && color.r <= 1.0)
    #expect(color.g >= 0.0 && color.g <= 1.0)
    #expect(color.b >= 0.0 && color.b <= 1.0)

    // Julia set with Seahorse Spiral preset
    let juliaEscape = FractalMath.evaluateEscapeTime(
      fractal: .julia,
      real: 1.5,
      imag: 1.5,
      juliaReal: -0.745,
      juliaImag: 0.186,
      maxIterations: 200
    )
    #expect(juliaEscape != nil)
  }
}
