import Foundation

/// Human-friendly geometric decomposition of a 2D affine transform.
public struct AffineGeometry2D: Equatable, Hashable, Sendable {
  public var scaleX: Double
  public var scaleY: Double
  public var rotationDegrees: Double
  public var shear: Double
  public var shiftX: Double
  public var shiftY: Double

  public init(
    scaleX: Double,
    scaleY: Double,
    rotationDegrees: Double,
    shear: Double,
    shiftX: Double,
    shiftY: Double
  ) {
    self.scaleX = scaleX
    self.scaleY = scaleY
    self.rotationDegrees = rotationDegrees
    self.shear = shear
    self.shiftX = shiftX
    self.shiftY = shiftY
  }
}

/// One affine contraction rule `x' = a*x + b*y + e`, `y' = c*x + d*y + f` with Markov weight.
public struct AffineTransform2D: Identifiable, Codable, Equatable, Hashable, Sendable {
  public static let linearRange: ClosedRange<Double> = -1.25...1.25
  public static let translationRange: ClosedRange<Double> = -6.0...6.0
  public static let weightRange: ClosedRange<Double> = 0.001...1.0

  public var id: String
  public var name: String
  public var a: Double
  public var b: Double
  public var c: Double
  public var d: Double
  public var e: Double
  public var f: Double
  public var weight: Double

  public init(
    id: String,
    name: String,
    a: Double,
    b: Double,
    c: Double,
    d: Double,
    e: Double,
    f: Double,
    weight: Double
  ) {
    self.id = id
    self.name = name
    self.a = Self.clamp(a, to: Self.linearRange)
    self.b = Self.clamp(b, to: Self.linearRange)
    self.c = Self.clamp(c, to: Self.linearRange)
    self.d = Self.clamp(d, to: Self.linearRange)
    self.e = Self.clamp(e, to: Self.translationRange)
    self.f = Self.clamp(f, to: Self.translationRange)
    self.weight = Self.clamp(weight, to: Self.weightRange)
  }

  public var determinant: Double {
    a * d - b * c
  }

  /// Lossless QR-style geometric decomposition into Scale X/Y, Rotation°, Shear, and Shift X/Y.
  public var decomposedGeometry: AffineGeometry2D {
    let rotRad = atan2(c, a)
    let scaleX = hypot(a, c)
    let cosR = cos(rotRad)
    let sinR = sin(rotRad)
    let shear = b * cosR + d * sinR
    let scaleY = -b * sinR + d * cosR
    return AffineGeometry2D(
      scaleX: scaleX,
      scaleY: scaleY,
      rotationDegrees: rotRad * 180.0 / .pi,
      shear: shear,
      shiftX: e,
      shiftY: f
    )
  }

  public func applying(geometry: AffineGeometry2D) -> AffineTransform2D {
    let rad = geometry.rotationDegrees * .pi / 180.0
    let cosR = cos(rad)
    let sinR = sin(rad)
    return AffineTransform2D(
      id: id,
      name: name,
      a: geometry.scaleX * cosR,
      b: geometry.shear * cosR - geometry.scaleY * sinR,
      c: geometry.scaleX * sinR,
      d: geometry.shear * sinR + geometry.scaleY * cosR,
      e: geometry.shiftX,
      f: geometry.shiftY,
      weight: weight
    )
  }

  public func mapPoint(x: Double, y: Double) -> Point2D {
    Point2D(x: a * x + b * y + e, y: c * x + d * y + f)
  }

  public func mapPoint(_ point: Point2D) -> Point2D {
    mapPoint(x: point.x, y: point.y)
  }

  public func shifted(dx: Double, dy: Double) -> AffineTransform2D {
    AffineTransform2D(id: id, name: name, a: a, b: b, c: c, d: d, e: e + dx, f: f + dy, weight: weight)
  }

  /// Rotates this transform around its mapped reference center so Copy Frames rotate smoothly in place.
  public func rotated(by deltaRadians: Double, refCenter: Point2D) -> AffineTransform2D {
    let center = mapPoint(x: refCenter.x, y: refCenter.y)
    let cosT = cos(deltaRadians)
    let sinT = sin(deltaRadians)
    let na = cosT * a - sinT * c
    let nb = cosT * b - sinT * d
    let nc = sinT * a + cosT * c
    let nd = sinT * b + cosT * d
    let ne = center.x - (na * refCenter.x + nb * refCenter.y)
    let nf = center.y - (nc * refCenter.x + nd * refCenter.y)
    return AffineTransform2D(id: id, name: name, a: na, b: nb, c: nc, d: nd, e: ne, f: nf, weight: weight)
  }

  /// Scales this transform around its mapped reference center, softly clamping to contractive range.
  public func scaled(by factor: Double, refCenter: Point2D) -> AffineTransform2D {
    guard factor.isFinite, factor > 0 else { return self }
    let center = mapPoint(x: refCenter.x, y: refCenter.y)
    let maxCol = max(hypot(a, c), hypot(b, d), 0.01)
    let clampedFactor = min(max(0.12, factor), 0.94 / maxCol)
    let na = a * clampedFactor
    let nb = b * clampedFactor
    let nc = c * clampedFactor
    let nd = d * clampedFactor
    let ne = center.x - (na * refCenter.x + nb * refCenter.y)
    let nf = center.y - (nc * refCenter.x + nd * refCenter.y)
    return AffineTransform2D(id: id, name: name, a: na, b: nb, c: nc, d: nd, e: ne, f: nf, weight: weight)
  }

  /// Sets shear around the transform's mapped reference center so Copy Frames skew in place.
  public func sheared(to newShear: Double, refCenter: Point2D) -> AffineTransform2D {
    let center = mapPoint(x: refCenter.x, y: refCenter.y)
    var geo = decomposedGeometry
    geo.shear = min(0.85, max(-0.85, newShear))
    let updated = applying(geometry: geo)
    let ne = center.x - (updated.a * refCenter.x + updated.b * refCenter.y)
    let nf = center.y - (updated.c * refCenter.x + updated.d * refCenter.y)
    return AffineTransform2D(
      id: id,
      name: name,
      a: updated.a,
      b: updated.b,
      c: updated.c,
      d: updated.d,
      e: ne,
      f: nf,
      weight: weight
    )
  }

  private static func clamp(_ value: Double, to range: ClosedRange<Double>) -> Double {
    guard value.isFinite else { return 0.0 }
    return min(range.upperBound, max(range.lowerBound, value))
  }
}

public enum ChaosPresetID: String, Codable, CaseIterable, Hashable, Sendable {
  case barnsleyFern
  case sierpinskiTriangle
  case mapleLeaf
  case spiralGalaxy
  case fractalTree
  case customSandbox
}

public enum ChaosColoringMode: String, Codable, CaseIterable, Hashable, Sendable {
  case density
  case byTransform

  public var displayName: String {
    switch self {
    case .density: "Density"
    case .byTransform: "By Transform"
    }
  }
}

public struct ChaosPreset: Identifiable, Equatable, Sendable {
  public let id: ChaosPresetID
  public let name: String
  public let defaultCenterX: Double
  public let defaultCenterY: Double
  public let defaultSpan: Double
  public let refCenterX: Double
  public let refCenterY: Double
  public let refHalfSize: Double
  public let transforms: [AffineTransform2D]

  public var refCenter: Point2D {
    Point2D(x: refCenterX, y: refCenterY)
  }

  public static let curated: [ChaosPreset] = [
    ChaosPreset(
      id: .barnsleyFern,
      name: "Barnsley Fern",
      defaultCenterX: 0.0,
      defaultCenterY: 5.0,
      defaultSpan: 11.4,
      refCenterX: 0.0,
      refCenterY: 5.0,
      refHalfSize: 5.0,
      transforms: [
        AffineTransform2D(id: "f1", name: "Stem", a: 0.00, b: 0.00, c: 0.00, d: 0.16, e: 0.00, f: 0.00, weight: 0.01),
        AffineTransform2D(
          id: "f2", name: "Main Frond", a: 0.85, b: 0.04, c: -0.04, d: 0.85, e: 0.00, f: 1.60, weight: 0.85),
        AffineTransform2D(
          id: "f3", name: "Left Leaflet", a: 0.20, b: -0.26, c: 0.23, d: 0.22, e: 0.00, f: 1.60, weight: 0.07),
        AffineTransform2D(
          id: "f4", name: "Right Leaflet", a: -0.15, b: 0.28, c: 0.26, d: 0.24, e: 0.00, f: 0.44, weight: 0.07),
      ]
    ),
    ChaosPreset(
      id: .sierpinskiTriangle,
      name: "Sierpiński Triangle",
      defaultCenterX: 0.0,
      defaultCenterY: 0.0,
      defaultSpan: 2.4,
      refCenterX: 0.0,
      refCenterY: 0.0,
      refHalfSize: 1.0,
      transforms: [
        AffineTransform2D(
          id: "f1", name: "Bottom-Left", a: 0.50, b: 0.00, c: 0.00, d: 0.50, e: -0.50, f: -0.433, weight: 0.333),
        AffineTransform2D(
          id: "f2", name: "Bottom-Right", a: 0.50, b: 0.00, c: 0.00, d: 0.50, e: 0.50, f: -0.433, weight: 0.333),
        AffineTransform2D(
          id: "f3", name: "Apex", a: 0.50, b: 0.00, c: 0.00, d: 0.50, e: 0.00, f: 0.433, weight: 0.334),
      ]
    ),
    ChaosPreset(
      id: .mapleLeaf,
      name: "Maple Leaf",
      defaultCenterX: 0.0,
      defaultCenterY: 0.0,
      defaultSpan: 5.4,
      refCenterX: 0.0,
      refCenterY: 0.0,
      refHalfSize: 2.4,
      transforms: [
        AffineTransform2D(
          id: "f1", name: "Stem", a: 0.14, b: 0.01, c: 0.00, d: 0.51, e: -0.08, f: -1.31, weight: 0.10),
        AffineTransform2D(
          id: "f2", name: "Left Lobe", a: 0.43, b: 0.52, c: -0.45, d: 0.50, e: 1.49, f: -0.75, weight: 0.35),
        AffineTransform2D(
          id: "f3", name: "Right Lobe", a: 0.45, b: -0.49, c: 0.47, d: 0.47, e: -1.62, f: -0.74, weight: 0.35),
        AffineTransform2D(
          id: "f4", name: "Crown", a: 0.49, b: 0.00, c: 0.00, d: 0.51, e: 0.02, f: 1.62, weight: 0.20),
      ]
    ),
    ChaosPreset(
      id: .spiralGalaxy,
      name: "Spiral Galaxy",
      defaultCenterX: 0.0,
      defaultCenterY: 0.0,
      defaultSpan: 4.2,
      refCenterX: 0.0,
      refCenterY: 0.0,
      refHalfSize: 1.8,
      transforms: [
        AffineTransform2D(
          id: "f1", name: "Spiral Arm", a: 0.80, b: -0.38, c: 0.38, d: 0.80, e: 0.25, f: 0.10, weight: 0.85),
        AffineTransform2D(
          id: "f2", name: "Counter Seed", a: -0.20, b: 0.28, c: -0.28, d: -0.20, e: -0.85, f: -0.35, weight: 0.15),
      ]
    ),
    ChaosPreset(
      id: .fractalTree,
      name: "Fractal Tree",
      defaultCenterX: 0.0,
      defaultCenterY: 0.55,
      defaultSpan: 1.7,
      refCenterX: 0.0,
      refCenterY: 0.55,
      refHalfSize: 0.72,
      transforms: [
        AffineTransform2D(id: "f1", name: "Trunk", a: 0.04, b: 0.00, c: 0.00, d: 0.45, e: 0.00, f: 0.00, weight: 0.08),
        AffineTransform2D(
          id: "f2", name: "Left Branch", a: 0.42, b: -0.42, c: 0.42, d: 0.42, e: 0.00, f: 0.40, weight: 0.38),
        AffineTransform2D(
          id: "f3", name: "Right Branch", a: 0.42, b: 0.42, c: -0.42, d: 0.42, e: 0.00, f: 0.40, weight: 0.38),
        AffineTransform2D(id: "f4", name: "Crown", a: 0.15, b: 0.00, c: 0.00, d: 0.45, e: 0.00, f: 0.45, weight: 0.16),
      ]
    ),
    ChaosPreset(
      id: .customSandbox,
      name: "Custom Sandbox",
      defaultCenterX: 0.0,
      defaultCenterY: 0.0,
      defaultSpan: 2.8,
      refCenterX: 0.0,
      refCenterY: 0.0,
      refHalfSize: 1.0,
      transforms: [
        AffineTransform2D(
          id: "f1", name: "Copy 1", a: 0.50, b: -0.14, c: 0.14, d: 0.50, e: -0.45, f: 0.10, weight: 0.34),
        AffineTransform2D(
          id: "f2", name: "Copy 2", a: 0.50, b: 0.14, c: -0.14, d: 0.50, e: 0.45, f: 0.10, weight: 0.34),
        AffineTransform2D(
          id: "f3", name: "Copy 3", a: 0.46, b: 0.00, c: 0.00, d: 0.46, e: 0.00, f: -0.45, weight: 0.32),
      ]
    ),
  ]

  public static func preset(for id: ChaosPresetID) -> ChaosPreset {
    curated.first { $0.id == id } ?? curated[0]
  }

  /// Generates 3–5 contractive affine rules with area-proportional Markov weights,
  /// auto-framed dead-center inside `[-0.86, +0.86]` via exact affine conjugation.
  public static func generateRandom(seed: UInt64? = nil) -> [AffineTransform2D] {
    var rng = SplitMix64(seed: seed ?? UInt64.random(in: 1...UInt64.max))
    let count = 3 + Int(rng.next() % 3)
    var generated: [AffineTransform2D] = []

    for idx in 0..<count {
      let isDominant = idx == 0 && rng.nextUnit() < 0.7
      let scaleX = isDominant ? (0.58 + rng.nextUnit() * 0.22) : (0.34 + rng.nextUnit() * 0.22)
      let scaleYMag = isDominant ? (0.56 + rng.nextUnit() * 0.22) : (0.34 + rng.nextUnit() * 0.22)
      let scaleY = (rng.nextUnit() < 0.25 ? -1.0 : 1.0) * scaleYMag
      let rotDeg = (rng.nextUnit() * 2.0 - 1.0) * (isDominant ? 42.0 : 140.0)
      let shear = (rng.nextUnit() * 2.0 - 1.0) * (isDominant ? 0.16 : 0.22)
      let angle = (Double(idx) / Double(count)) * (.pi * 2.0) + (rng.nextUnit() - 0.5) * 0.6
      let radius = 0.45 + rng.nextUnit() * 0.45

      let base = AffineTransform2D(
        id: "f\(idx + 1)",
        name: "Copy \(idx + 1)",
        a: 0.5,
        b: 0.0,
        c: 0.0,
        d: 0.5,
        e: 0.0,
        f: 0.0,
        weight: 0.2
      )
      var rule = base.applying(
        geometry: AffineGeometry2D(
          scaleX: scaleX,
          scaleY: scaleY,
          rotationDegrees: rotDeg,
          shear: shear,
          shiftX: cos(angle) * radius,
          shiftY: sin(angle) * radius
        )
      )
      rule.weight = max(0.08, abs(rule.determinant))
      generated.append(rule)
    }

    return autoFrame(transforms: generated, rng: &rng)
  }

  private static func autoFrame(transforms: [AffineTransform2D], rng: inout SplitMix64) -> [AffineTransform2D] {
    let totalWeight = transforms.reduce(0.0) { $0 + $1.weight }
    guard totalWeight > 0 else { return transforms }

    var px = 0.0
    var py = 0.0
    var minX = Double.infinity
    var maxX = -Double.infinity
    var minY = Double.infinity
    var maxY = -Double.infinity

    for step in 0..<2_400 {
      var pick = rng.nextUnit() * totalWeight
      var chosen = transforms[transforms.count - 1]
      for candidate in transforms {
        pick -= candidate.weight
        if pick <= 0 {
          chosen = candidate
          break
        }
      }
      let next = chosen.mapPoint(x: px, y: py)
      if !next.x.isFinite || !next.y.isFinite || abs(next.x) > 1e4 || abs(next.y) > 1e4 {
        px = 0.0
        py = 0.0
        continue
      }
      px = next.x
      py = next.y
      if step >= 40 {
        minX = min(minX, px)
        maxX = max(maxX, px)
        minY = min(minY, py)
        maxY = max(maxY, py)
      }
    }

    guard minX.isFinite, maxX > minX, maxY > minY else { return transforms }
    let midX = (minX + maxX) * 0.5
    let midY = (minY + maxY) * 0.5
    let halfExtent = max(maxX - minX, maxY - minY) * 0.5
    let scale = 0.86 / max(halfExtent, 0.05)

    return transforms.map { rule in
      let nextE = scale * (rule.a * midX + rule.b * midY + rule.e - midX)
      let nextF = scale * (rule.c * midX + rule.d * midY + rule.f - midY)
      return AffineTransform2D(
        id: rule.id,
        name: rule.name,
        a: rule.a,
        b: rule.b,
        c: rule.c,
        d: rule.d,
        e: nextE,
        f: nextF,
        weight: rule.weight
      )
    }
  }
}

private struct SplitMix64 {
  private var state: UInt64

  init(seed: UInt64) {
    self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
  }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  mutating func nextUnit() -> Double {
    Double(next() >> 11) * (1.0 / Double(1 << 53))
  }
}
