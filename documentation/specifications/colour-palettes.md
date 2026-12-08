# Colour palettes: specification

Feature 3 from [design.md](../design.md). Adds 8 curated cyclic colour palettes, smooth vs. banded colouring, configurable fractal interior tones, manual offset and density controls, and live animated colour cycling — all running directly on the GPU with zero extra shader branching and 100% on-device persistence.

## 1. Goals

- Let the user switch between 8 vivid, seamless cyclic palettes while watching the fractal recolour in real time without a tall sheet hiding the canvas.
- Keep fractals expressive at every zoom depth via manual **Offset**, logarithmic **Density**, **Smooth / Banded** colouring, and **Interior** colour presets.
- Support smooth, hypnotic live **colour cycling** (including inside Pure Canvas mode) with zero battery drain while paused.

## 2. Data model

### 2.1 Built-in cyclic palettes (`FractalPaletteID`)

Every palette defines 5 cyclic RGB stops sampled with cosine interpolation and normalized positions `[0.00, 0.24, 0.50, 0.74, 0.90]` wrapping smoothly from stop 4 back to stop 0 across `0.90 → 1.00`, plus a matching dark-tinted interior colour.

| ID | Display name | Stop 0 (0.00) | Stop 1 (0.24) | Stop 2 (0.50) | Stop 3 (0.74) | Stop 4 (0.90) | Tinted interior |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `nebula` | Nebula (default) | `#0B0915` | `#3D1E7A` | `#8B5CF6` | `#38BDF8` | `#F5E9FF` | `#06040D` |
| `classicUltra` | Classic Ultra | `#000764` | `#206BCB` | `#EDFFFF` | `#FFAA00` | `#310230` | `#020518` |
| `solarFlare` | Solar Flare | `#120408` | `#8E1212` | `#F97316` | `#FACC15` | `#FFFBEB` | `#0E0305` |
| `abyssalOcean` | Abyssal Ocean | `#030B1A` | `#0C4A6E` | `#06B6D4` | `#67E8F9` | `#ECFEFF` | `#020812` |
| `neonCyber` | Neon Cyber | `#0D0620` | `#D946EF` | `#7C3AED` | `#22D3EE` | `#A7F3D0` | `#090416` |
| `goldenHour` | Golden Hour | `#1E102E` | `#9D2C56` | `#F47261` | `#FBBF24` | `#FEF3C7` | `#12081B` |
| `emeraldMist` | Emerald Mist | `#041510` | `#0F5132` | `#10B981` | `#6EE7B7` | `#ECFDF5` | `#030E0A` |
| `monochromeInk` | Monochrome Ink | `#09090B` | `#3F3F46` | `#A1A1AA` | `#FAFAFA` | `#71717A` | `#050507` |

### 2.2 Colour settings (`PaletteSettings`)

Stored as a shared property on `ExplorerState` (shared across Mandelbrot and Julia) and persisted in `explorer-state.json`:

| Field | Type | Default | Range / Values | Notes |
| --- | --- | --- | --- | --- |
| `paletteID` | `FractalPaletteID` | `.nebula` | 8 built-in palettes | Active gradient |
| `offset` | `Double` | `0.0` | `[0.0, 1.0)` | Wraps modulo `1.0`; displayed as `0%`–`100%` |
| `density` | `Double` | `1.0` | `[0.25, 8.0]` | Colour repeat multiplier; displayed as `0.25×`–`8.0×` |
| `coloringMode` | `ColoringMode` | `.smooth` | `.smooth`, `.banded` | Continuous potential vs. discrete iteration steps |
| `interiorStyle` | `InteriorStyle` | `.black` | `.black`, `.white`, `.tinted` | `#000000`, `#FFFFFF`, or palette's dark-tinted base |
| `cycleSpeed` | `Double` | `1.0` | `[0.2, 4.0]` | Multiplier over base rate `0.15` cycles/sec; displayed as `0.2×`–`4.0×` |

### 2.3 Session-only state (not persisted)

| Field | Type | Default on launch | Notes |
| --- | --- | --- | --- |
| `isCyclingPalette` | `Bool` | `false` | Always starts paused on cold launch |
| `isPaletteBarOpen` | `Bool` | `false` | Controls visibility of `PaletteOverlayBar` |

## 3. Screens and components

### 3.1 `PaletteToggleButton` (on `ExplorerScreen`)

- Positioned at the **bottom-right** of the canvas (mirroring `ZoomReadout` at the bottom-left) so the top toolbar stays uncrowded on iPhone portrait.
- Native Liquid Glass circular button (`paintpalette` symbol; `.fill` variant tinted with `color-primary` when `PaletteOverlayBar` is open; `44 × 44 pt` minimum touch target).
- Fades out alongside `ZoomReadout` in Pure Canvas mode.
- Tapping toggles `PaletteOverlayBar`.

### 3.2 `PaletteOverlayBar` (floating live-preview canvas bar)

Liquid Glass floating card matching `JuliaOverlayBar` (`cornerRadius: 24`, dark tinted glass backdrop) anchored at the bottom of the canvas so the user sees the fractal recolour live:

1. **Header row:**
   - Leading: active palette name (`text-caption` semibold, `color-text-primary`, e.g. `"Nebula"`).
   - Trailing: compact **Play / Pause cycling** toggle button (`play.fill` / `pause.fill`, tinted with `color-primary` when playing) and **Close** button (`xmark`).
2. **Swatch row:**
   - All **8 circular gradient swatches** visible at once in a single non-scrolling `HStack` (zero horizontal scrolling, zero edge clipping on any screen width or orientation).
   - Each swatch renders a crisp diagonal gradient preview of its palette; the active swatch displays a `color-primary` selection ring and subtle scale highlight.
   - Accessible label on each swatch names the palette (e.g. `"Solar Flare"`).
3. **Sliders:**
   - **Offset** (`0%`–`100%`) with fixed-width monospaced readout (`100%` footprint).
   - **Density** (`0.25×`–`8.0×`, mapped logarithmically via $\log_2(\text{density}) \in [-2, +3]$) with fixed-width monospaced readout (`8.00×` / `1.0×` footprint).
   - **Responsive layout:** stacked vertically in portrait / narrow widths; side-by-side in compact-height landscape (`maxWidth: 620`, identical to `JuliaOverlayBar`) with `ZoomReadout` at bottom-left and `PaletteToggleButton` at bottom-right.

### 3.3 `ColourControls` section (inside `ControlsPanel`)

Added inside the `Controls` sheet (iPhone) and inspector (iPad & macOS), below `Max iterations`:

1. **Section header:** `"Colour"` on the left, quiet icon-only `ResetColourButton` (`arrow.counterclockwise`, tooltip `"Reset colour settings"`, disabled when already at defaults) on the right.
2. **Colouring mode:** native segmented `Picker` — `Smooth` | `Banded`.
3. **Interior:** native segmented `Picker` — `Black` | `White` | `Tinted`.
4. **Cycle speed:** `ParameterSlider` (`0.2×` to `4.0×`, step `0.1`, default `1.0×`) with a compact Play/Pause button alongside or above so users can preview speed live.

### 3.4 Overlay coordination rules

- Opening `PaletteOverlayBar` hides `JuliaOverlayBar` while open (never stacking two floating cards); closing `PaletteOverlayBar` while on Julia restores `JuliaOverlayBar`.
- On compact iPhone (`usesCompactSheet`), opening `PaletteOverlayBar` closes the `ControlsPanel` sheet, and opening `ControlsPanel` closes `PaletteOverlayBar`.
- Entering Pure Canvas hides `PaletteToggleButton` and `PaletteOverlayBar` (while keeping active colour cycling running smoothly!).

## 4. Rules

- **Unified GPU shader sampling:** `FractalUniforms` passes the 5 RGB palette stops, interior RGB colour, `paletteOffset`, `paletteDensity`, and `isSmoothColoring` flag directly to Metal. All 8 palettes share one cosine-interpolated shader function with zero per-palette branching.
- **Colouring formula:**
  - *Non-escaped pixel (interior):* renders in `interiorColor` (`#000000` for Black, `#FFFFFF` for White, or the palette's dark-tinted colour for Tinted).
  - *Escaped pixel:*
    - When `coloringMode == .smooth`: $\nu = \max(0, n + 1 - \log_2(\log_2 |z_n|))$.
    - When `coloringMode == .banded`: $\nu = n$.
    - Palette coordinate: $t = \operatorname{fract}(\nu \times 0.032 \times \text{density} + \text{offset})$.
- **Logarithmic Density slider:** Slider value $s \in [-2.0, +3.0]$ maps to $\text{density} = 2^s \in [0.25, 8.0]$. Formatted with 2 decimals below `1.0` (`0.25×`, `0.50×`) and 1 decimal at or above `1.0` (`1.0×`, `2.5×`, `8.0×`).
- **Animated colour cycling:**
  - While `isCyclingPalette == true`, `MTKView` renders continuously at display refresh rate and advances `offset = (offset + dt * 0.15 * cycleSpeed).truncatingRemainder(dividingBy: 1.0)`.
  - While `isCyclingPalette == false`, `MTKView` stays paused (`isPaused = true`, demand-driven redraws only) for zero idle power draw.
  - Manually scrubbing the **Offset** slider automatically pauses active cycling (`isCyclingPalette = false`) so the slider never fights the user's finger.
  - Cycling does **not** write `explorer-state.json` on every frame; the current `offset` is persisted when cycling pauses, when another setting changes, or when the app backgrounds.
- **Sharing & Reset View:** Palette settings are shared across Mandelbrot and Julia. Tapping `Reset View` resets only the viewport, leaving palette settings untouched. `ResetColourButton` resets all `PaletteSettings` to defaults (`Nebula`, `0%`, `1.0×`, `Smooth`, `Black`, `1.0×` speed) and pauses cycling.
- **macOS keyboard shortcuts:** `P` toggles `PaletteOverlayBar`; `Space` toggles Play/Pause colour cycling.
- **Backward-compatible persistence:** Decoding an older `explorer-state.json` lacking `palette` fields succeeds silently with default `PaletteSettings`.

## 5. Edge cases

| Case | What happens |
| --- | --- |
| Existing `explorer-state.json` has no palette fields | Decodes cleanly with default `PaletteSettings` (`Nebula`, `0%`, `1.0×`, `Smooth`, `Black`, `1.0×`). |
| Persisted JSON contains unknown palette ID or out-of-range numbers | Falls back to `.nebula` and clamps `density` to `[0.25, 8.0]`, `cycleSpeed` to `[0.2, 4.0]`, and wraps `offset` into `[0.0, 1.0)`. |
| User drags Offset slider while colour cycling is playing | Cycling pauses immediately and Offset tracks the user's thumb smoothly. |
| User switches between Mandelbrot and Julia while cycling | Active palette and live cycling continue seamlessly on the new fractal. |
| User enters Pure Canvas while cycling is playing | All chrome hides, and live colour cycling continues uninterrupted across the full screen. |
| User opens Palette bar on Julia | `PaletteOverlayBar` smoothly replaces `JuliaOverlayBar`; closing it restores `JuliaOverlayBar`. |
| User taps Reset View | Viewport resets to default `1.0×`; chosen palette, offset, density, mode, and interior are preserved. |
| App launches after quitting while cycling was playing | Restores last persisted offset and palette settings with cycling paused (`isCyclingPalette == false`). |
| Rapidly tapping Reset Colour when already at defaults | Button is disabled at defaults; no redundant state writes. |

## 6. Open questions

None — ready to draw in the prototype.
