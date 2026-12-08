# 0009: Pure-Swift BigFloat, CPU reference orbits, and scaled GPU perturbation

Date: 2026-12-08 · Status: accepted

## Context

Feature 4 (Deep zoom engine) removes the ~`1e12×` 64-bit floating-point zoom ceiling so users can zoom seamlessly to `1e100×`, `1e1000×`, and beyond on both Mandelbrot and Julia sets across iOS and macOS, while keeping interactive gestures smooth and maintaining zero third-party or LGPL/GPL native C dependencies.

## Decision

1. **Pure-Swift `BigFloat` in `FractalisCore`:** Implement a zero-dependency, `Sendable` arbitrary-precision binary floating-point type backed by normalized little-endian `[UInt64]` limbs (`limbs.count` growing dynamically with `log10Zoom`) using Swift's hardware 64×64→128-bit `UInt64.multipliedFullWidth(by:)`.
2. **`log10Zoom` scale representation:** Store viewport zoom as `log10Zoom: Double` (with no upper ceiling) instead of raw `Double`, avoiding `1e308` overflow while keeping zoom math additive and precision sizing exact (`requiredPrecisionBits = max(128, ceil(log10Zoom * log2(10)) + 64)`).
3. **Hybrid three-tier GPU renderer writing to the shared `.rg32Float` escape cache:**
   - `log10Zoom < 11.0`: Direct GPU emulated double-float shader with ping-pong incremental pan-strip caching.
   - `11.0 <= log10Zoom < 30.0`: Background cancellable CPU `BigFloat` reference orbit (`[SIMD2<Float>]`) + fast GPU `float2` perturbation with single-pass **Zhuoran rebasing** (`|Z_n + delta| < |delta|`).
   - `log10Zoom >= 30.0`: Same compact `[SIMD2<Float>]` reference orbit (since unescaped $|Z_n| \le 4$ always fits in `Float`) paired with exponent-scaled `FloatExp` GPU perturbation (`mantissa: float2, exp: int`) so pixel deltas never underflow IEEE-754 `Float` even at `1e1000×` and beyond.
4. **Live GPU affine preview:** While pinching, panning, or computing a deep reference orbit, Pass 2 (`fractalColorFragment`) transforms the previously cached `.rg32Float` escape texture directly on the GPU so the canvas responds at 60–120fps and cancels stale background orbits immediately.

## Consequences

- **Easier:** Zero external C libraries (no GMP/MPFR licensing or cross-compilation issues for iOS/macOS App Store), full Swift 6.4 strict concurrency safety, seamless integration with Feature 3's cached `.rg32Float` palettes & 120fps colour cycling, and single-pass glitch elimination via Zhuoran rebasing.
- **Harder:** Extreme depths beyond `1e2000×` with hundreds of thousands of iterations take multiple seconds on CPU for the single reference orbit (mitigated by cancellable background tasks, live GPU-scaled previews, and progress feedback in `ZoomReadout`; Series Approximation / Bilinear Approximation can be added later on top of this exact `BigFloat` + `ReferenceOrbit` layer).
- **Rejected alternatives:** Bundling GMP/MPFR (LGPL licensing friction on iOS static linking and cross-compilation overhead); pure CPU tile rendering at deep zoom (100× slower than GPU perturbation).
