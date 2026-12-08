# Mandelbrot to Julia mode: specification

Feature 5 from [design.md](../design.md). Lets the user interactively pick or drag a glowing crosshair reticle along the Mandelbrot boundary — at any zoom depth, including deep zoom — and watch its corresponding Julia set morph live at 60–120fps, then expand that exact full-precision Julia set to full screen in one tap.

## 1. Goals

- Make the mathematical connection between every point $c$ on the Mandelbrot boundary and its Julia set $z_{n+1} = z_n^2 + c$ visceral, immediate, and 60–120fps smooth.
- Adapt layout cleanly to every screen size: a draggable floating Picture-in-Picture (PiP) card on iPhone portrait, and a 50/50 side-by-side split view on landscape iPhone, iPad, and macOS.
- Keep Mandelbrot panning, pinching, deep zoom, and all 8 colour palettes (including live colour cycling) working seamlessly while linked mode is active.

## 2. Data model

### 2.1 Session-only linked-mode state (not persisted)

All Mandelbrot-to-Julia linked mode fields live on `ExplorerState` as session-only fields (resetting to off on cold launch, matching `isPureCanvas` and `isPaletteBarOpen`):

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `isMandelbrotToJuliaActive` | `Bool` | `false` | Active only when `activeFractal == .mandelbrot`; switching to `.julia` turns it off |
| `linkedJuliaRealBig` | `BigFloat` | Mandelbrot center `Re` on activation | Full arbitrary-precision real part of the sampled point $c$ |
| `linkedJuliaImagBig` | `BigFloat` | Mandelbrot center `Im` on activation | Full arbitrary-precision imaginary part of the sampled point $c$ |

### 2.2 PiP corner preference (UI session state)

| Field | Type | Default | Values |
| --- | --- | --- | --- |
| `pipCorner` | `LinkedJuliaPiPCorner` | `.topRight` | `.topLeft`, `.topRight`, `.bottomLeft`, `.bottomRight` |

### 2.3 Reticle coordinate conversion (`FractalMath`)

- `screenToComplexBigFloat(point:viewportSize:viewport:) -> (real: BigFloat, imag: BigFloat)`: converts a screen tap/drag point on the Mandelbrot canvas into full arbitrary-precision `BigFloat` coordinates at `BigFloat.requiredPrecisionBits(forLog10Zoom: viewport.log10Zoom)`.
- `complexToScreenPoint(real:imag:viewportSize:viewport:) -> Point2D`: projects `(linkedJuliaRealBig, linkedJuliaImagBig)` back to Mandelbrot screen coordinates using `BigFloat` subtraction + `FloatExp` division so the reticle stays anchored accurately even at `1e1000×` zoom!
- `clampedLinkedPoint(real:imag:viewportSize:viewport:inset:) -> (real: BigFloat, imag: BigFloat, wasClamped: Bool)`: after a Mandelbrot pan or zoom, if the projected reticle point leaves the inset safe rectangle (`inset = 28 pt`), clamps its screen position gently inside the inset margin and updates `(real, imag)` accordingly so the reticle is never lost off-screen.

## 3. Screens and components

### 3.1 `MandelbrotToJuliaToggleButton` (bottom canvas bar)

- Appears on the bottom-right canvas bar directly to the left of `PaletteToggleButton` **when `activeFractal == .mandelbrot`**.
- Liquid Glass circular/capsule button matching `PaletteToggleButton` (`44 × 44 pt` minimum touch target), using SF Symbol `sparkles.rectangle.stack` (or `rectangle.split.2x1` / filled accent tint when active) and tooltip `"Mandelbrot to Julia"`.
- Tapping toggles `isMandelbrotToJuliaActive`:
  - **On:** Initializes `(linkedJuliaRealBig, linkedJuliaImagBig)` to the current `mandelbrotView` center (or keeps the current `juliaRealBig`/`juliaImagBig` if that point already lies inside the visible Mandelbrot viewport!), so the reticle immediately appears cleanly on screen.
  - **Off:** Dismisses the reticle and live Julia preview, returning to full-screen Mandelbrot.

### 3.2 `LinkedCrosshairReticle` (over Mandelbrot canvas)

- A crisp, high-contrast glowing crosshair reticle rendered over the Mandelbrot canvas at `(linkedJuliaRealBig, linkedJuliaImagBig)`:
  - Outer soft dark halo + `color-primary` ring (`28 pt` diameter) + crisp center dot + 4 short crosshair ticks so it stays legible over both bright filaments and deep-black interiors.
  - Generous `48 × 48 pt` invisible hit target for easy thumb dragging.
- **Gestures on Mandelbrot canvas while linked mode is active:**
  - **Drag reticle** (touch begins within `34 pt` of reticle center): scrubs `(linkedJuliaRealBig, linkedJuliaImagBig)` smoothly at 60–120fps without moving the Mandelbrot map (`0` Mandelbrot redraws; only the live Julia preview updates!).
  - **Single tap on Mandelbrot canvas:** jumps the crosshair reticle straight to the tapped complex coordinate (Pure Canvas toggle is suppressed while linked mode is active so tapping always picks a point cleanly).
  - **Drag elsewhere / two-finger pan / pinch / scroll-wheel / double-tap:** pans and zooms the Mandelbrot map normally; the reticle stays anchored to its complex coordinate $c$, gently clamping to the `28 pt` inset edge if panned off-screen.

### 3.3 Adaptive live Julia preview (`LinkedJuliaPreview`)

Always renders the Julia set for `(linkedJuliaRealBig, linkedJuliaImagBig)` at `1.0×` zoom using the **same active colour palette, smoothing mode, interior style, offset, density, and live 120fps colour cycling** as the main canvas.

#### A. Compact portrait layout (iPhone portrait: `width < 560 && !isCompactHeight`) — Floating PiP card
- Default position: **top-right corner** below the navigation bar (`16 pt` margin).
- Size: `164 × 164 pt` rounded glass card (`radius-lg`, subtle `1 pt` glass border and soft elevation shadow).
- **Header overlay (top of card):** subtle translucent gradient with compact close button (`xmark`, dismisses linked mode) on top-left and expand icon (`arrow.up.left.and.arrow.down.right`, opens full-screen Julia) on top-right.
- **Footer overlay (bottom of card):** crisp monospaced single-line coordinate pill (`-0.745 + 0.186i`, 3–4 decimals).
- **Tap card body (or expand icon):** promotes to full-screen Julia at the exact full-precision `(linkedJuliaRealBig, linkedJuliaImagBig)`.
- **Drag card:** smoothly drags the PiP card and springs to snap to the nearest of the 4 safe corners (`.topLeft`, `.topRight`, `.bottomLeft`, `.bottomRight`) so it never blocks a Mandelbrot spiral the user is inspecting.

#### B. Wide layout (iPhone landscape, iPad, macOS: `width >= 560 || isCompactHeight`) — 50/50 split-screen
- Divides the canvas into two equal halves separated by a crisp `1 pt` divider (`color-border`):
  - **Left half (50%):** Interactive Mandelbrot canvas with `LinkedCrosshairReticle` and `ZoomReadout` anchored bottom-left.
  - **Right half (50%):** Live `1.0×` Julia preview canvas with a floating glass **header pill** showing `"Julia"` + monospaced `c` readout (`-0.745 + 0.186i`), an **`Explore full screen`** expand button (`arrow.up.left.and.arrow.down.right`), and a close (`×`) button to exit linked mode.
- Tapping the right pane or the expand button promotes to full-screen Julia at that exact full-precision `c`.

## 4. Rules

- **Full-precision promotion (`openLinkedJuliaFullScreen()`):**
  - Transfers `(linkedJuliaRealBig, linkedJuliaImagBig)` clamped to `[-2.0, +2.0]` into `state.juliaRealBig` / `state.juliaImagBig`.
  - Pushes `juliaView` onto `juliaHistory` if `juliaView != .defaultJulia`, resets `juliaView = .defaultJulia`, turns `isMandelbrotToJuliaActive = false`, closes Controls if open, and switches `activeFractal = .julia`.
  - Returning to Mandelbrot via the top `Mandelbrot | Julia` switcher preserves the exact Mandelbrot viewport.
- **Fast 60–120fps Julia preview rendering:**
  - Because the live preview always renders Julia at `1.0×` zoom (`scale ≈ 0.005`), it uses the fast direct GPU double-float Metal pipeline (`fractalEscapeFragment` + `fractalColorFragment`) with `256`–`320` iterations — rendering in `< 1 ms` per frame even while Mandelbrot is zoomed to `1e100×`!
  - Full arbitrary-precision `BigFloat` coordinates are preserved in `(linkedJuliaRealBig, linkedJuliaImagBig)` so promoting to full screen and zooming deeply into that Julia set retains every single digit.
- **Overlay coordination:**
  - Opening `PaletteOverlayBar` works alongside linked mode (both Mandelbrot and the live Julia preview update colours in lockstep!).
  - Switching `activeFractal` to `.julia` automatically sets `isMandelbrotToJuliaActive = false`.
  - `ControlsPanel` remains usable on both compact sheets and side inspectors; on compact portrait, opening the Controls sheet temporarily hides the PiP card behind the sheet smoothly.

## 5. Edge cases

| Case | What happens |
| --- | --- |
| User taps `MandelbrotToJuliaToggleButton` at `1e120×` Mandelbrot zoom | Reticle spawns at viewport center; dragging reticle updates `BigFloat` `c` at full 448-bit precision; live `1.0×` Julia renders instantaneously on GPU while full precision is preserved on expand. |
| User pans Mandelbrot so the reticle reaches the screen edge | Reticle clamps smoothly to the `28 pt` inset margin and updates `c` continuously so it never disappears off-screen. |
| User rotates iPhone from portrait to landscape while linked mode is active | Seamlessly transitions from floating PiP card to 50/50 side-by-side split view while keeping the exact same `(linkedJuliaRealBig, linkedJuliaImagBig)` point selected. |
| User drags PiP card onto another corner on portrait iPhone | Card snaps cleanly with a spring animation to the nearest safe corner (avoiding the top nav bar and bottom zoom/palette buttons). |
| User enables live colour cycling while linked mode is active | Both the Mandelbrot canvas and live Julia preview cycle colours in synchronized 60–120fps lockstep. |
| User picks a Mandelbrot point outside `[-2, +2]` (e.g. `-2.8 + 0.0i`) | Live Julia preview renders the disconnected dust for that point accurately; promoting to full-screen Julia clamps `c` to `juliaParameterRange` (`[-2.0, +2.0]`) per existing Julia slider rules. |
| User taps `Reset View` while linked mode is active | Resets Mandelbrot to `1.0×` (`-0.5 + 0i`); reticle remains anchored to its complex coordinate (or clamps inside the new view) and stays active. |

## 6. Open questions

None — ready to draw in the prototype.
