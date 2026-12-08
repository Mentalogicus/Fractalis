# Interactive fractal explorer

Lets the user explore the Mandelbrot and Julia sets at interactive 60 fps on iOS and macOS with smooth panning, cursor/pinch-centered zooming, live parameter tweaking, a distraction-free Pure Canvas mode, and automatic state restoration. It is the primary screen of Fractalis and the foundation that later features (colour palettes, unlimited big-number deep zoom, Mandelbrot-to-Julia linked mode, chaos-game fractals, bookmarks, and video export) build on.

## 1. Purpose and limits

### 1.1 What version 1 does

- Renders the **Mandelbrot set** and **Julia set** on the GPU using emulated double-float arithmetic for smooth zooming up to `1e12×`.
- Supports live **Max iterations** control (an **Auto** mode that increases iterations with zoom, or manual control from `50` to `5,000`).
- Supports live **Julia constant** ($c = c_x + c_y i$) sliders from `-2.0` to `+2.0`, 5 curated Julia presets, a one-tap **Explore Julia here** jump from Mandelbrot's current center, and quiet clipboard **Copy** / **Paste** for sharing or testing coordinates.
- Supports natural panning and zooming on iPhone, iPad, and Mac, plus **Step Back** (last 20 views) and **Reset View**.
- Keeps each fractal's last view and Step Back history independently when switching between Mandelbrot and Julia.
- Provides a full-bleed canvas with floating translucent controls (half-height bottom sheet on iPhone; collapsible right inspector on iPad and Mac) and a **Pure Canvas** toggle to hide all interface elements.
- Shows a quiet bottom-left zoom badge on the canvas, and full center coordinates, iteration count, and quiet **Copy** inside Controls.
- Renders using one built-in smooth cosmic Nebula gradient (no harsh colour bands).
- Automatically restores the user's session state across app switches and restarts.

### 1.2 What version 1 does not do

| Not in version 1 | Later |
| --- | --- |
| Additional escape-time fractals (Burning Ship, Tricorn, Multibrot, Newton) | Added as a follow-up fractal-library expansion after Feature 1 proves the engine |
| Selectable colour palettes and palette cycling | Feature 2: Colour palettes |
| Arbitrary-precision big-number zoom past `1e12×` | Feature 3: Deep zoom engine |
| Picking a Mandelbrot border point to drive Julia live | Feature 4: Mandelbrot to Julia mode |
| Chaos-game / Markov-chain fractals (Barnsley fern) | Feature 5: Chaos game (Markov-chain) fractals |
| Saved bookmarks and high-resolution image export | Feature 6: Bookmarks and still-image export |
| Progressive zoom-in video export | Feature 7: Zoom video export |
| Box-zoom rectangle selection | Deferred unless requested after natural gestures are tested |

## 2. Data

| Field | Example | Rules |
| --- | --- | --- |
| `activeFractal` | `mandelbrot` | Enum: `mandelbrot` or `julia`. Required. Default: `mandelbrot`. Persisted locally. |
| `centerReal` | `-0.5` | Double-float pair (`hi`, `lo`) per fractal. Required. Default: `-0.5` (Mandelbrot), `0.0` (Julia). Range: `-4.0` to `+4.0`. Persisted locally. |
| `centerImag` | `0.0` | Double-float pair (`hi`, `lo`) per fractal. Required. Default: `0.0` (Mandelbrot and Julia). Range: `-4.0` to `+4.0`. Persisted locally. |
| `zoom` | `4280.0` | Positive `Double` per fractal relative to default span (`1.0×`). Required. Default: `1.0`. Min: `0.25`. Max: `1e12`. Persisted locally. |
| `iterationMode` | `auto` | Enum: `auto` or `manual`. Required. Default: `auto`. Persisted locally. |
| `manualIterations` | `512` | Integer. Required when `iterationMode == manual`. Default: `256`. Min: `50`. Max: `5000`. Step: `10`. Persisted locally. |
| `juliaReal` | `-0.745` | `Double`. Required for Julia. Default: `-0.745` (Seahorse Spiral). Min: `-2.0`. Max: `+2.0`. Slider step: `0.001` (stores full `Double` precision when set via **Explore Julia here** or **Paste**). Persisted locally. |
| `juliaImag` | `0.186` | `Double`. Required for Julia. Default: `0.186` (Seahorse Spiral). Min: `-2.0`. Max: `+2.0`. Slider step: `0.001` (stores full `Double` precision when set via **Explore Julia here** or **Paste**). Persisted locally. |
| `viewHistory` | `[(c, 1.0), (c, 4.2)]` | Ordered stack per fractal of `(centerReal, centerImag, zoom)`. Max 20 entries (oldest dropped). Persisted locally. |
| `isControlsOpen` | `false` | Boolean. Default: `false` on iPhone, `false` on iPad and Mac. Persisted locally. |
| `isPureCanvas` | `false` | Boolean. Session-only (always resets to `false` on cold launch). |

### Curated Julia presets

| Preset name | `juliaReal` ($c_x$) | `juliaImag` ($c_y$) |
| --- | --- | --- |
| Seahorse Spiral (default) | `-0.745` | `+0.186` |
| Douady's Rabbit | `-0.123` | `+0.745` |
| Dendrite | `0.000` | `+1.000` |
| San Marco | `-0.750` | `0.000` |
| Siegel Disk | `-0.391` | `-0.587` |

## 3. Screens

Component names below match the exact SwiftUI component names required by `design-system.md`.

### 3.1 `ExplorerScreen`

Full-bleed window/screen with `FractalCanvas` edge-to-edge behind all overlays:

- **Top overlay (`TopFloatingBar`):** Translucent surface (`color-surface` with `color-border`, `radius-md`, `spacing-md` inset from safe area):
  - Left: `FractalSwitcher` segmented pill (`Mandelbrot` | `Julia`, highlighted with `color-primary-tint` and `color-primary`).
  - Right: `StepBackButton` (undo arrow, disabled at 40% opacity when `viewHistory` is empty), `ResetViewButton` (reset icon, returns active fractal to default center/zoom and pushes the previous view onto `viewHistory`), and `ControlsToggleButton` (sliders icon, toggles `ControlsPanel`).
- **Bottom-left overlay (`ZoomReadout`):** Translucent Liquid Glass pill showing the active zoom in `text-numeric` (`SF Mono`) — formatted as `1.0×`, `4,280×` below `100,000×`, and scientific notation like `1.4e9×` from `100,000×` upward. In portrait phone layout when `JuliaOverlayBar` is visible, `ZoomReadout` sits `spacing-sm` above its top-left edge; in landscape, iPad, and macOS layouts, `ZoomReadout` stays anchored at the bottom-left corner aligned with the bottom of `JuliaOverlayBar`.
- **Bottom floating Julia controls (`JuliaOverlayBar`):** Shown whenever `activeFractal == julia` and `ControlsPanel` is closed (and fades out over 200 ms in Pure Canvas mode). Compact translucent Liquid Glass card floating at the bottom of the screen so the Julia set stays unobstructed while morphing live:
  - Native `Menu` preset selector (`Seahorse Spiral ⌄`, `Douady's Rabbit`, `Dendrite`, `San Marco`, `Siegel Disk`, or `Custom` when dragged off a preset) — zero horizontal edge clipping.
  - Compact **Real ($c_x$)** and **Imaginary ($c_y$)** sliders (`-2.0` to `+2.0`, step `0.001`) with live `text-numeric` readouts, stacked vertically in portrait and arranged side-by-side in compact-height landscape (~84 pt total height).
- **Top-center non-blocking notice (`ZoomLimitToast`):** Appears calmly for 3 seconds when the user attempts to zoom past `1e12×`: *"Maximum zoom for this version reached — deep zoom coming soon."*
- **Pure Canvas mode:** Single-tapping `FractalCanvas` on iOS or pressing `H` on macOS fades `TopFloatingBar`, `ZoomReadout`, `JuliaOverlayBar`, and `ControlsPanel` out over 200 ms. Tapping the canvas again or pressing `H` restores them.
- **Loading / sharpening state:** No blocking spinner. If a high-iteration frame takes longer than 150 ms, a subtle 8 pt Nebula Violet pulse dot appears inside `ZoomReadout` until the crisp frame finishes.
- **Error state (`RenderErrorView`):** Shown only if the device cannot initialize a Metal GPU pipeline; displays a calm centered message (`color-text-primary` / `color-error` icon) stating that hardware graphics support is required.

### 3.2 `ControlsPanel`

Presented as a half-height translucent bottom sheet on **iPhone** (leaving the upper half of `FractalCanvas` visible so Julia parameter changes are seen live) and as a 300 pt wide collapsible floating right inspector on **iPad and macOS** (`⌘I` toggles it on Mac). Top to bottom:

1. **Header:** Title `"Controls"` (`text-heading`) and close button.
2. **`IterationsControl`:**
   - `AutoIterationsToggle` (`Auto`, on by default) showing the computed iteration count in `text-numeric`.
   - `IterationsSlider` (`50` to `5,000`, step `10`, disabled while `Auto` is on) with a `text-numeric` readout.
3. **`JuliaControls` (shown only when `activeFractal == julia`):**
   - Header row with label `"Julia constant (c)"` and a quiet icon-only `PasteJuliaConstantButton` (paste icon, tooltip `"Paste coordinates into c"`) that reads coordinates from the clipboard, clamps them to `[-2.0, +2.0]`, updates `juliaReal` and `juliaImag`, and briefly shows a green `Pasted` badge (`color-success` / `color-on-success`, 1.5 s) or a calm red `Invalid` badge (`color-error` / `color-on-error`, 2 s) if the clipboard does not contain parseable coordinates.
   - `JuliaPresetPicker`: horizontal scrollable row of preset pills (`Seahorse Spiral`, `Douady's Rabbit`, `Dendrite`, `San Marco`, `Siegel Disk`). Selecting a preset updates `juliaReal` and `juliaImag` immediately and marks that pill active; dragging either slider or pasting/transferring a custom point clears the active preset highlight.
   - `ParameterSlider` for **Real ($c_x$)** (`-2.000` to `+2.000`) with `text-numeric` value (displays 3 decimal places for slider/preset values, or up to 6 decimal places when set with higher precision from Mandelbrot or Paste).
   - `ParameterSlider` for **Imaginary ($c_y$)** (`-2.000` to `+2.000`) with `text-numeric` value.
4. **`CoordinatesCard`:**
   - Header row with `"Coordinates"` caption on the left and a quiet icon-only `CopyCoordinatesButton` (copy icon, tooltip `"Copy coordinates"`) on the right. Tapping it copies `Re: <val>, Im: <val>, Zoom: <val>` to the clipboard and briefly shows a green `Copied` badge (`color-success` / `color-on-success`) for 1.5 seconds.
   - `CenterReadout` displaying `Re`, `Im` (up to 12 decimal places in `text-numeric`), and active `Zoom`.
   - `ExploreJuliaHereButton` (shown only when `activeFractal == mandelbrot`, styled as `PrimaryButton`): sets `juliaReal` and `juliaImag` to the current Mandelbrot center (clamped to `[-2.0, +2.0]`), saves Julia's previous view onto Julia's `viewHistory`, resets Julia's view to `1.0×` at `(0, 0)`, switches `activeFractal` to `julia`, and closes `ControlsPanel` for an unobstructed full-screen reveal of the new Julia set.

## 4. Rules

- **Coordinate mapping:** At `zoom == 1.0`, the shortest viewport axis spans `3.0` units in the complex plane (so a 4:3 screen spans `4.0 × 3.0`, keeping aspect ratio `1:1` with zero stretching on any screen size or orientation).
- **Fractal equations:**
  - *Mandelbrot:* $z_0 = 0$, $z_{n+1} = z_n^2 + c$ where $c$ is the pixel coordinate.
  - *Julia:* $z_0$ is the pixel coordinate, $z_{n+1} = z_n^2 + c$ where $c = \text{juliaReal} + \text{juliaImag}\cdot i$.
- **Smooth continuous colouring:** Use escape radius $R = 4.0$ ($|z_n|^2 > 16.0$). Points that do not escape within `activeIterations` render in deep-space black (`#06040D`). Escaped points compute $\nu = n + 1 - \log_2(\log_2 |z_n|)$ and map $\nu$ smoothly along the built-in cosmic Nebula gradient (`#0B0915` → `#3D1E7A` → `#8B5CF6` → `#38BDF8` → `#F5E9FF`, cycling smoothly).
- **Auto iterations formula:** When `iterationMode == auto`, compute `activeIterations = clamp(round(200 + 180 * log10(max(zoom, 1.0))), 200, 5000)`. Example: at `zoom = 1×` → `200`; at `zoom = 1,000×` → `740`; at `zoom = 1e9×` → `1,820`; at `zoom = 1e12×` → `2,360`.
- **Gestures and shortcuts:**
  - *Pan:* 1-finger drag (iOS) or click-and-drag (macOS) moves the fractal 1:1 with pointer movement.
  - *Zoom:* 2-finger pinch (iOS) or trackpad pinch / scroll wheel (macOS) zooms smoothly around the pinch center or mouse cursor so the point under the user's fingers/cursor stays anchored.
  - *Double-tap / double-click:* Zooms in `2×` centered on the tapped/clicked point (animated smoothly over 220 ms).
  - *macOS keyboard shortcuts:* `+` / `=` zooms in `1.5×`, `-` zooms out `1.5×`, `0` resets view, `⌘Z` steps back, `⌘I` toggles Controls, `H` toggles Pure Canvas.
- **Coordinate paste parsing:** `PasteJuliaConstantButton` accepts Fractalis's copied format (`Re: -0.7436438, Im: +0.1318259, Zoom: 4,280×`) as well as plain coordinate pairs (`-0.745, 0.186`, `-0.745 0.186`, or `-0.745 + 0.186i`). Parsed values are clamped to `[-2.0, +2.0]`.
- **History snapshots:** A snapshot is pushed onto `viewHistory` when a pan/zoom gesture finishes (not on every intermediate drag frame), before double-tap zoom, before `Reset View`, and onto Julia's history before `ExploreJuliaHereButton` resets Julia's view. Maximum 20 entries per fractal.
- **60 fps responsiveness:** If rendering a full-resolution frame during an active drag, pinch, or Julia slider scrub takes longer than 16 ms, render at `0.5×` resolution during motion and immediately re-render at full native Retina resolution when the gesture ends.
- **State restoration:** Persist state automatically after gestures settle, when parameters change, and when the app moves to the background. On cold launch, restore all persisted fields except `isPureCanvas`, which always starts `false`.

## 5. Edge cases

| Case | What happens |
| --- | --- |
| User zooms past `1e12×` | Zoom clamps cleanly at `1e12×`, the frame stays crisp with no blocky artifacts, and `ZoomLimitToast` appears once per attempt. |
| User zooms out past `0.25×` | Zoom clamps cleanly at `0.25×` so the fractal never shrinks to an unreachable speck. |
| User taps Step Back with empty history | `StepBackButton` is disabled; `⌘Z` does nothing gracefully. |
| User rotates iPhone/iPad or resizes Mac window | `centerReal`, `centerImag`, and `zoom` stay anchored; the canvas re-renders at the new aspect ratio with zero distortion. |
| User taps Copy Coordinates twice rapidly | Clipboard updates and the green `Copied` badge resets its 1.5 s timer cleanly without stacking badges. |
| User taps Paste into Julia with non-coordinate clipboard text | Parameters remain unchanged and a calm red `Invalid` badge appears for 2 s. |
| User taps Explore Julia here when Mandelbrot center is outside `[-2.0, +2.0]` | Both components clamp cleanly to `[-2.0, +2.0]`, Julia resets to `1.0×`, and Controls closes cleanly. |
| Saved state file is missing or corrupted on launch | Falls back silently to default Mandelbrot state (`center = (-0.5, 0.0)`, `zoom = 1.0`, `auto` iterations) without crashing. |
| Metal GPU device unavailable | Displays `RenderErrorView` explaining that hardware graphics support is required. |
| User switches from zoomed Mandelbrot to Julia and back | Mandelbrot restores its exact zoomed coordinates and history; Julia keeps its own independent coordinates, parameters, and history. |

## 6. Open questions

None — ready to draw in the prototype after Tooling and AI instruction files are complete.
