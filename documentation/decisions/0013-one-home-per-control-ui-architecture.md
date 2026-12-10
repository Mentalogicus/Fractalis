# 0013: One Home per Control UI architecture

- **Date:** 2026-12-09
- **Status:** Accepted
- **Specification:** `documentation/specifications/ui-consolidation.md`

## Context

As Fractalis grew across five interactive features (Mandelbrot/Julia explorer, Colour Palettes, Deep Zoom, Mandelbrot-to-Julia, and Chaos Game), each feature introduced a dedicated floating canvas overlay for tactile live play while retaining or duplicating matching controls inside the `Controls` sheet/inspector:
- Julia presets and `cₓ`/`cᵧ` sliders existed in both `JuliaOverlayBar` and `ControlsPanel`.
- Chaos presets, randomize (`dice`), and `+`/`−` rule buttons existed in both `ChaosOverlayBar` and `ChaosControls`.
- Colour cycling Play/Pause existed in both `PaletteOverlayBar` and `ColourControls`.
- Chaos `Controls` displayed escape-time `Smooth/Banded` and `Interior` pickers that had no effect on Chaos shaders.
- `Explore Julia here` in `CoordinatesCard` overlapped with live Mandelbrot-to-Julia (`sparkles`).
- `arrow.counterclockwise` was overloaded across 4 distinct reset/replay actions and `sparkles` across 3 distinct actions.

## Decision

1. **Adopt the "One Home per Control" rule across iOS and macOS:**
   - **Canvas overlays** exclusively own live tactile play (presets, Julia `c` sliders + clipboard paste, Chaos Edit Frames / `+` / `−` / randomize, Palette swatches / Smooth-Banded toggle / offset / density / Cycle Play-Pause, Mandelbrot→Julia reticle & preview).
   - **`Controls` sheet / inspector** exclusively owns precision math, rendering style, coordinate inspection, and diagnostics — never repeating controls that already live on the canvas.
2. **Keep floating bars visible alongside the iPad/macOS side inspector:**
   - Hide `JuliaOverlayBar` and `ChaosOverlayBar` only behind the compact iPhone bottom sheet (`usesCompactSheet && isControlsOpen`) or when `PaletteOverlayBar` is open. On iPad and macOS, the side `.inspector` and floating bar coexist cleanly so no control becomes unreachable when the inspector is open.
3. **Consolidate 100% of colour controls into `PaletteOverlayBar` and remove `ColourControls` from `Controls`:**
   - `Smooth | Banded` moves into the header of `PaletteOverlayBar` (shown whenever palette gradient colouring is active: Mandelbrot, Julia, and Chaos *Density* mode).
   - `Cycle speed` moves into `PaletteOverlayBar` as a compact `1.0×` pill button that opens an anchored vertical slider popover (`0.2×…4.0×`), alongside an inline `Reset` action when colour settings are modified.
   - The `Interior` (`Black | White | Tinted`) control is removed from the UI (interiors and Chaos backgrounds remain pure cosmic black, while `PaletteSettings.interiorStyle` stays defaulted to `.black` in `FractalisCore` for backward-compatible JSON persistence).
   - `ColourControls` and `ChaosTransformSection` are removed from `ControlsPanel`, leaving `Controls` focused solely on precision math (`Max iterations`, `Coordinates`, Chaos `Colouring`/`Point budget`) and `Diagnostics`. In Chaos edit mode, all transform geometry is edited via canvas copy-frame handles and the selected frame's probability is scrubbed via a colour-matched floating probability slider pill directly above `ChaosOverlayBar`.
4. **Replace the cramped top-center segmented fractal switcher with a native top-leading Liquid Glass `Menu` pill:**
   - Displays the active fractal name + `chevron.down` (e.g. `Mandelbrot ⌄`) inside a native `ToolbarItem` (`.topBarLeading` on iOS, `.navigation` on macOS) so it matches the exact 44 pt Liquid Glass height of the right-side action group, leaves the center of the canvas open, and scales effortlessly as Burning Ship, Tricorn, Multibrot, and Newton are added.
5. **Bottom-align and simplify `LinkedJuliaSplitPane` & remove redundant `✕` dismiss buttons:**
   - Pin the Julia coordinate pill (bottom-leading) and a 44×44 Liquid Glass icon-only expand button (`arrow.up.left.and.arrow.down.right`, without `"Explore"` text) (bottom-trailing) to the bottom of `LinkedJuliaSplitPane`, matching the bottom baseline of the Mandelbrot pane and clearing the top of the Julia fractal.
   - Remove redundant `✕` buttons from `PaletteOverlayBar`, `LinkedJuliaSplitPane`, and `LinkedJuliaPiPCard` so every floating overlay toggles cleanly from its highlighted bottom-right button (`paintpalette` / `sparkles`).
6. **Enforce strict icon disambiguation:**
   - `arrow.counterclockwise` is reserved for camera `Reset View`.
   - Section-level resets in `Controls` and `PaletteOverlayBar` use explicit `"Reset"` text buttons.
   - `sparkles` is reserved exclusively for Mandelbrot→Julia; Julia presets use `atom`.

## Consequences

- Every control in Fractalis has one unambiguous home, shrinking `ControlsPanel` dramatically on iPhone and eliminating dead settings in Chaos mode.
- Upcoming features (Bookmarks, Still-Image Export, Zoom Video Export) have a clear rule for whether each new control belongs on the canvas or in `Controls`.
- iPad and macOS users can inspect exact numbers in the side inspector while still scrubbing Julia `c` or triggering Chaos presets/randomizer on the canvas bar.
