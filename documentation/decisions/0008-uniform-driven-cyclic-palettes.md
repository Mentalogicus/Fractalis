# 0008: Uniform-driven cyclic palettes and demand-driven cycling

Date: 2026-12-07 · Status: accepted

## Context

Feature 3 (Colour palettes) adds 8 built-in cyclic palettes, smooth vs. banded colouring, configurable interior colours, manual offset/density sliders, and live animated colour cycling. We need a single source of truth for palette definitions shared by `FractalisCore` (CPU reference & unit tests), SwiftUI (gradient swatch previews), and Metal (GPU fragment shader), without multiplying GPU shader permutations or burning battery when cycling is paused.

## Decision

1. **Two-pass cached escape-time field (`.rg32Float`):** Split GPU rendering into two passes:
   - **Pass 1 (`fractalEscapeFragment`):** Evaluates the double-float escape-time loop into a `.private` `.rg32Float` offscreen texture storing `(smoothNu, bandedNu)` (or `(-1, -1)` for interior pixels). Re-runs **only** when fractal kind, viewport, `maxIterations`, Julia constant, or drawable size changes.
   - **Pass 2 (`fractalColorFragment`):** Reads the cached `(smoothNu, bandedNu)` texel 1:1 and applies the active 5-stop cosine palette, `offset`, `density`, `coloringMode`, and `interiorColor` from `ColorUniforms`. Live colour cycling, palette switching, offset/density scrubbing, Smooth/Banded toggling, and interior changes run at full display refresh rate (`60–120 fps`) regardless of zoom depth or iteration count.
2. **Uniform-driven 5-stop cyclic palettes:** Define all 8 palettes as pure-Swift `FractalPalette` values in `FractalisCore` (5 RGB stops at normalized positions `[0.00, 0.24, 0.50, 0.74, 0.90]` plus a dark-tinted interior RGB) and pass the active palette's stops via `ColorUniforms`, keeping one unified shader path with zero per-palette branching.
3. **Demand-driven `MTKView` cycling:** Keep `MTKView.isPaused = true` at rest and switch `isPaused = false` only while `isCyclingPalette == true` (advancing `paletteOffset` by display frame delta `dt * 0.15 * cycleSpeed` wrapped modulo `1.0`). Do not write `explorer-state.json` on intermediate animation frames; persist the updated `paletteOffset` when cycling pauses, when another control changes, or when the app moves to the background.

## Consequences

- **Easier:** Adding or tuning palettes happens in one Swift file (`FractalPalette.swift`) with automatic parity across SwiftUI swatches, CPU tests, and Metal shaders; zero shader recompilation or texture lifecycle overhead; zero idle battery draw when cycling is paused.
- **Harder:** Future user-editable palettes with arbitrary stop counts (e.g., 2–32 stops) will eventually replace the 5-stop uniform block with a 1D Metal lookup texture (`MTLTexture` of e.g. 1024 RGBA8 texels).
- **Rejected alternatives:** Hardcoding `switch (paletteID)` inside `FractalShaders.metal` (duplicates palette colour hexes across Swift and Metal and risks drift); allocating a 1D `MTLTexture` per palette now (unnecessary complexity while all v1 palettes share a fixed 5-stop cosine spline).
