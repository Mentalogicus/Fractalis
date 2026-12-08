# ADR 0010: Dedicated GPU preview canvas for Mandelbrot-to-Julia mode

- **Date:** 2026-12-08
- **Status:** Accepted
- **Feature:** `documentation/specifications/mandelbrot-to-julia-mode.md`

## Context

Feature 5 (**Mandelbrot to Julia mode**) displays a live `1.0×` Julia set simultaneously alongside the Mandelbrot canvas — either inside a draggable `164 × 164 pt` floating PiP card (iPhone portrait) or in a 50/50 side-by-side split pane (landscape, iPad, macOS). Dragging the glowing reticle across the Mandelbrot boundary must update the live Julia set at 60–120fps without triggering Mandelbrot redraws, even when Mandelbrot is deeply zoomed (`1e100×+`).

## Decision

Render the live Julia preview with a lightweight dedicated `LinkedJuliaMetalRenderer` + `MTKView` (`LinkedJuliaPreviewCanvas`) sharing the exact compiled `MTLLibrary` (`fractalEscapeFragment` and `fractalColorFragment`) and synchronized `PaletteSettings` / `livePaletteOffset`:

1. **Zero coupling to Mandelbrot's escape cache:** Scrubbing the reticle only redraws the compact `1.0×` Julia preview (`256` iterations, `< 0.5 ms` on GPU), leaving Mandelbrot's `.rg32Float` escape texture and deep-zoom `refOrbitBuffer` completely untouched.
2. **Unified shaders and palettes:** Reuses the exact same Metal shaders and 8 cyclic colour palettes (including live 60–120fps colour cycling) so both canvases match colour, smoothing, and interior styling identically.
3. **Full `BigFloat` precision handoff:** `ExplorerState` stores `(linkedJuliaRealBig, linkedJuliaImagBig)` at full arbitrary precision; the `1.0×` preview projects them to `DoubleFloat` for instant GPU rendering while promoting to full-screen Julia preserves every arbitrary-precision digit.

## Consequences

- **Pros:** Smooth 120fps scrubbing over deeply zoomed Mandelbrot views, zero shader duplication, clean SwiftUI adaptive layout switching between floating PiP and 50/50 split-screen.
- **Cons:** Maintains a second lightweight `MTKView` only while `isMandelbrotToJuliaActive == true` (automatically torn down when linked mode is closed).
