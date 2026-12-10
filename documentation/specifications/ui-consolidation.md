# UI Consolidation ("One Home per Control"): specification

## 1. Goal

Eliminate duplicate controls, mode-irrelevant rows, and ambiguous icons that accumulated across Mandelbrot, Julia, Colour Palettes, Mandelbrot-to-Julia, and Chaos Game — establishing a single, predictable information architecture on both iOS and macOS before adding Bookmarks, Image Export, and Video Export.

## 2. Core rule: One Home per Control

Every user action lives in **exactly one** place:

| Surface | Owns | Never contains |
| --- | --- | --- |
| **Top toolbar** | Top-leading native Liquid Glass **Fractal `Menu` pill** (`Mandelbrot ⌄` / `Julia ⌄` / `Chaos ⌄`, scalable to future fractals, with `⌘1`/`⌘2`/`⌘3` shortcuts), top-trailing camera navigation (`Step Back`, `Reset View`) + `Controls` toggle | Mode-specific parameter sliders or preset menus; cramped multi-segment switchers |
| **Canvas overlays** (`JuliaOverlayBar`, `ChaosOverlayBar`, `PaletteOverlayBar`, `MandelbrotToJuliaOverlay`) | **Live tactile play** — controls manipulated while watching the fractal respond in real time (presets, Julia `c` sliders + paste, Chaos Edit Frames / `+` / `−` / randomize / replay, Palette swatches / offset / density / Cycle play-pause, Mandelbrot→Julia reticle & preview) | Precision math settings, diagnostics, rendering style toggles |
| **`Controls` sheet / inspector** (`ControlsPanel`) | **Precision, math, rendering configuration & diagnostics** — controls adjusted occasionally or requiring exact numeric inspection | Copies of presets, play/pause, randomize, `+`/`−` rule buttons, Julia sliders, or legacy jump shortcuts already on the canvas |

## 3. Floating bar visibility across devices

- **Compact bottom sheet (iPhone):** `JuliaOverlayBar` and `ChaosOverlayBar` hide while the `Controls` bottom sheet is open (and whenever `PaletteOverlayBar` is open) so controls never collide behind the sheet.
- **Side inspector (iPad & macOS):** `JuliaOverlayBar` and `ChaosOverlayBar` **remain visible** alongside the `.inspector` sidebar (they still hide when `PaletteOverlayBar` is open) so live play controls remain accessible without closing the precision inspector.

## 4. Per-mode control inventory

### 4.1 Mandelbrot mode

- **Canvas overlays:**
  - `ZoomReadout` (bottom-left)
  - `MandelbrotToJuliaToggleButton` (`sparkles`, bottom-right) — sole entry point into Mandelbrot→Julia mode
  - `PaletteToggleButton` (`paintpalette`, bottom-right)
  - When Mandelbrot→Julia is active:
    - `LinkedCrosshairReticle` on the Mandelbrot canvas.
    - `LinkedJuliaPiPCard` (portrait): compact 164×164 preview with icon-only expand button (`arrow.up.left.and.arrow.down.right`) in top-right and `c` readout at bottom (**`✕` removed** — tap the highlighted `sparkles` toggle to close).
    - `LinkedJuliaSplitPane` (landscape/iPad/macOS): coordinate pill (`Julia +0.063 + 0.624i`) pinned to **bottom-leading** and a 44×44 Liquid Glass icon-only **expand button** (`arrow.up.left.and.arrow.down.right`, no `"Explore"` text, no `✕` button) pinned to **bottom-trailing** — matching the exact bottom baseline of `ZoomReadout` and `✨ / 🎨` on the Mandelbrot half and leaving the entire upper Julia fractal unobstructed.
- **`Controls` sheet / inspector:**
  - **Max iterations** (`Auto` toggle + logarithmic `Manual limit` slider)
  - **Coordinates** (`Re`, `Im`, `Zoom` + Copy/Paste buttons; **`Explore Julia here` removed**)
  - **Diagnostics** (`Share crash reports` toggle, optional TestFlight `Send test event` button, version footer)
  - **`ColourControls` section completely removed** (all colour controls live in `PaletteOverlayBar`).

### 4.2 Julia mode

- **Canvas overlays:**
  - `ZoomReadout` (bottom-left)
  - `PaletteToggleButton` (`paintpalette`, bottom-right)
  - `JuliaOverlayBar` (floating bottom bar):
    - Header row: Preset dropdown pill (leading `atom` icon + preset title + `chevron.up.chevron.down` — **no** `sparkles` icon) on the left; `StatusBadge` (`Pasted` / `Invalid`) + **`Paste coordinates into c`** (`doc.on.clipboard`) button on the right.
    - Sliders: `cₓ` and `cᵧ` (`-2.0 ... +2.0`, step `0.001`).
- **`Controls` sheet / inspector:**
  - **Max iterations**
  - **Coordinates** (`Re`, `Im`, `Zoom` + Copy/Paste)
  - **Diagnostics**
  - **`JuliaControls` and `ColourControls` sections completely removed.**

### 4.3 Chaos Game mode

- **Canvas overlays:**
  - `ZoomReadout` (bottom-left)
  - `PaletteToggleButton` (`paintpalette`, bottom-right)
  - `ChaosOverlayBar` (floating bottom bar):
    - **iPhone portrait (2-row rounded card):** Top row has preset dropdown pill (`leaf`, natural hugging width) + `Edit Frames` toggle (`square.on.square.dashed`); bottom row has `+` / `−` / `?` (when `Edit Frames` is active), `dice` (randomize), Replay crystallization (`backward.end.fill`), and live point count readout. (Chaos Play/Pause removed because GPU crystallization completes in <0.5 s.)
    - **Landscape / iPad / macOS (single-row sleek capsule, ~46 pt tall):** All Chaos controls sit on one compact horizontal capsule row with no empty spacer gap — matching the height of `ZoomReadout` and `PaletteToggleButton` so the full fractal stays visible. When `Edit Frames` is active, `+` / `−` / `?` appear inline in the same capsule and `ChaosFrameLegendPill` floats directly above it.
- **`Controls` sheet / inspector:**
  - **Chaos Game** section:
    - Header: title `"Chaos Game"`, **`info.circle`** (`How Chaos Game works`), and text **`Reset`** button (replaces icon-only `arrow.counterclockwise`). **No** `dice` button.
    - Body: `Colouring` segmented picker (`Density | By Rule`) + `Point budget` slider. **No** duplicate preset pill strip.
  - **Transforms** section:
    - Header: `"Transforms"` + selected rule label (`f1 · Stem`).
    - Body: `f1…fN` rule selector pills (**no** `+`/`−` buttons), geometric sliders (`Probability`, `Scale X`, `Scale Y`, `Rotation`, `Shear`, `Shift X`, `Shift Y`), and expandable `Raw Matrix (a–f)`.
  - **Diagnostics** section.
  - **`ColourControls` section completely removed** (all colour controls live in `PaletteOverlayBar`).

### 4.4 Colour Palettes overlay (`PaletteOverlayBar`)

- **100% of colour controls live here** (no `Colour` section in `Controls`):
  - Header row:
    - Left: compact **`Smooth | Banded`** segmented toggle (shown in Mandelbrot, Julia, and Chaos *Density* modes; hidden in Chaos *By Rule* mode). Active palette name text is omitted so controls have room (swatches retain their names as accessibility labels and macOS tooltips).
    - Right: compact text **`Reset`** button (visible when colour settings differ from defaults or cycling is active), **`1.0×`** cycle-speed button (tapping opens a compact vertical slider popover `0.2×…4.0×` anchored to the button), and the **`Cycle` / `Pause`** pill button.
  - **`✕` close button removed** — tapping the highlighted bottom-right `paintpalette` button toggles the drawer closed.
  - Swatch row: all 8 curated cyclic palettes.
  - Sliders: `Offset` (`0%…100%`) and `Density` (`0.25×…4.0×`).

## 5. Icon disambiguation rules

| SF Symbol / Label | Exclusive meaning |
| --- | --- |
| `arrow.counterclockwise` | Top toolbar **Reset View** (camera pan/zoom reset) only |
| `backward.end.fill` | Chaos bar **Replay crystallization** |
| Text **`Reset`** button | Section-level resets inside `Controls` (`Chaos Game`, `Colour`) |
| `sparkles` | **Mandelbrot → Julia** toggle exclusively |
| `atom` | **JuliaOverlayBar** preset dropdown pill |
| `leaf` | **ChaosOverlayBar** preset dropdown pill |

## 6. Behavioural invariants & regression tests

- `ExplorerEngine.exploreJuliaHere()` may remain tested in `FractalisCore` or be kept backward-compatible, while `CoordinatesCard` no longer renders `ExploreJuliaHereButton`.
- `ExplorerEngine.pasteJuliaConstant(from:)` continues to power the `Paste coordinates into c` button now located inside `JuliaOverlayBar`.
- `ExplorerEngine.togglePaletteCycling()` continues to power `PaletteOverlayBar`'s sole `Cycle` / `Pause` control.
- `ExplorerEngine.resetChaosPreset()` and `ExplorerEngine.resetPaletteSettings()` continue to power the text `Reset` buttons in `Controls`.
- All existing persistence and state restoration behaviour remains unchanged.
