# Chaos game (Markov-chain) fractals: specification

Feature 6 from [design.md](../design.md). Adds point-by-point Iterated Function System (IFS / Markov-chain) fractals to Fractalis — featuring 5 curated classics (**Barnsley Fern**, **Sierpiński Triangle**, **Maple Leaf**, **Spiral Galaxy**, **Fractal Tree**) plus a **Custom Sandbox** and an interactive **Copy-Frame Builder** so users can directly drag, resize, rotate, add, and remove transforms (`2–8` rules) on the canvas and watch their own fractals crystallize in real time.

## 1. Goals

- Make Iterated Function Systems immediately intuitive through play: users can toggle on-canvas **Copy Frames** (wireframe boxes showing where each transform $f_1 \dots f_n$ stamps a shrunken copy of the whole fractal) and directly drag, scale, rotate, add, or delete boxes while the attractor reshapes live at 60–120fps.
- Ship 5 iconic presets plus a clean **Custom Sandbox** starter (`2` symmetric half-size boxes ready to sculpt), while allowing users to freely add, remove, or reshape transforms on **any** preset.
- Render crisp, glowing point-cloud fractals up to `2,000,000` points on Metal GPU with progressive crystallization (~1.5 s buildup, Play/Pause & Replay) and seamless integration with all 8 Fractalis colour palettes.
- Support independent pan & pinch-to-zoom (`Step Back` & `Reset View`) with zoom-aware GPU sampling so zooming into any frond or branch stays sharp.

## 2. Data model

### 2.1 Top-level fractal kind (`FractalKind`)

Extends `FractalKind`:
- `.mandelbrot` (`displayName = "Mandelbrot"`)
- `.julia` (`displayName = "Julia"`)
- `.chaos` (`displayName = "Chaos"`)

### 2.2 Affine transform (`AffineTransform2D`) & geometric decomposition

Represents one affine contraction rule:

$$x_{n+1} = a \cdot x_n + b \cdot y_n + e, \qquad y_{n+1} = c \cdot x_n + d \cdot y_n + f$$

| Field | Type | Range | Notes |
| --- | --- | --- | --- |
| `id` | `String` | — | Stable rule ID (`"f1"`, `"f2"`, …) |
| `name` | `String` | — | Human-readable role (e.g., `"Bottom-Left"`, `"Main Frond"`, `"Copy 3"`) |
| `a`, `b`, `c`, `d` | `Double` | `-1.25 ... +1.25` | Linear matrix entries (divergence guard resets runaway orbits safely) |
| `e`, `f` | `Double` | `-6.0 ... +6.0` | Translation offset |
| `weight` | `Double` | `0.001 ... 1.0` | Raw selection weight; normalized across all rules so $\sum p_i = 1$ |

Lossless geometric decomposition (`AffineGeometry2D`) for intuitive sliders & Copy-Frame handles:
- `scaleX = hypot(a, c)` (range `-1.1 ... +1.1`)
- `rotationRadians = atan2(c, a)` (displayed in degrees `-180° ... +180°`)
- `shear = b * cos(rot) + d * sin(rot)` (range `-1.0 ... +1.0`)
- `scaleY = -b * sin(rot) + d * cos(rot)` (range `-1.1 ... +1.1`)
- `shiftX = e`, `shiftY = f` (and center-preserving rotate/scale helpers around the transform's mapped reference center!)

### 2.3 Curated presets & Custom Sandbox (`ChaosPreset` & `ChaosPresetID`)

Each preset provides its rules, default framing (`defaultCenterX`, `defaultCenterY`, `defaultSpan`), and canonical reference square (`refCenterX`, `refCenterY`, `refHalfSize`) used to draw the Copy-Frame overlay:

1. **Barnsley Fern** (`barnsleyFern`, default): 4 rules (`Stem`, `Main Frond`, `Left Leaflet`, `Right Leaflet`), center `(0, 5)`, span `11.0`, ref square `(0, 5) ± 5.0`.
2. **Sierpiński Triangle** (`sierpinskiTriangle`): 3 rules (`Bottom-Left`, `Bottom-Right`, `Apex`), center `(0, 0)`, span `2.4`, ref square `(0, 0) ± 1.0`.
3. **Maple Leaf** (`mapleLeaf`): 4 rules (`Stem`, `Left Lobe`, `Right Lobe`, `Crown`), center `(0, 0)`, span `5.2`, ref square `(0, 0) ± 2.4`.
4. **Spiral Galaxy** (`spiralGalaxy`): 2 rules (`Spiral Arm`, `Counter Seed`), center `(0, 0)`, span `4.2`, ref square `(0, 0) ± 1.8`.
5. **Fractal Tree** (`fractalTree`): 4 rules (`Trunk`, `Left Branch`, `Right Branch`, `Crown`), center `(0, 0.55)`, span `1.6`, ref square `(0, 0.55) ± 0.72`.
6. **Custom Sandbox** (`customSandbox`): starts with 2 clean symmetric `0.5×` contractive boxes (`Copy 1` left, `Copy 2` right, rotated `±15°`), center `(0, 0)`, span `2.8`, ref square `(0, 0) ± 1.0` — ready to drag, rotate, scale, and extend with `+` (up to `8` transforms, minimum `2`).

### 2.4 Colouring mode (`ChaosColoringMode`)

- `.density` (default): maps $\log(1 + \text{hitCount}) / \log(1 + \text{maxDensity})$ through the active Fractalis colour palette (supports Offset, Density, Smooth/Banded, Interior background, and live 120fps colour cycling).
- `.byTransform`: colours each pixel by the rule index $f_1 \dots f_n$ that generated it, mapped to distinct stops of the active Fractalis palette and modulated by log hit-density brightness.

### 2.5 Persisted & session-only state

Persisted on `ExplorerState` (backward-compatible decoding defaulting to Barnsley Fern for legacy `explorer-state.json`):
- `chaos: ChaosSettings` (`presetID`, `transforms` `2...8`, `selectedTransformIndex`, `pointBudget` `50_000...2_000_000` default `500_000`, `coloringMode`)
- `chaosView: ViewportState` and `chaosHistory: [ViewportState]` (up to 20 snapshots)

Session-only (not persisted):
- `isChaosPlaying: Bool` (default `true`)
- `isEditingChaosFrames: Bool` (default `false`; automatically enabled when picking `Custom Sandbox` so the user can immediately grab the boxes!)
- `highlightedTransformIndex: Int?` (briefly highlights the selected rule's region on tap and continuously while dragging its box or sliders)
- `chaosReplayToken: UInt64`
- `renderedChaosPoints: Int`

## 3. Screens and components

### 3.1 Top toolbar (`FractalSwitcher`)

- Three-segment native picker: **`Mandelbrot | Julia | Chaos`**.
- `PaletteToggleButton` works across all 3 fractals; `MandelbrotToJuliaToggleButton` only appears when `activeFractal == .mandelbrot`.

### 3.2 `ChaosOverlayBar` (floating bottom glass bar on Chaos canvas)

Shown when `activeFractal == .chaos && !isControlsOpen && !isPaletteBarOpen`:
- **Preset picker (`Menu`):** Native glass pill listing all 5 presets + **`Custom Sandbox`**.
- **Edit Frames toggle (`square.on.square.dashed`):** Toggles the on-canvas **Copy-Frame Builder** overlay (`isEditingChaosFrames`). When active, displays compact **`+`** (add transform, up to 8) and **`−`** (remove selected transform, min 2) buttons right in the bar.
- **Playback & Randomize controls:** **Randomize** (`dice`, generates a brand-new contractive, auto-framed 3–5 rule fractal and triggers progressive crystallization), **Play / Pause** (`play.fill` / `pause.fill`), **Replay** (`arrow.counterclockwise`), and compact monospaced point readout (`500k` or `240k / 500k`).

### 3.3 `ChaosCopyFramesOverlay` (on-canvas interactive Copy-Frame Builder)

Displayed over the Chaos canvas whenever `isEditingChaosFrames == true`:
- Draws a subtle dashed outer **Reference Frame** showing the bounding box of the whole fractal.
- Draws one colour-coded wireframe parallelogram (`f₁`, `f₂`, …) for each transform rule showing exactly where that "copy lens" places a shrunken copy of the Reference Frame, labeled with a compact pill (`f₁`, `f₂`, …).
- **Z-order & hit-target priority:** The selected frame and its three manipulation handles (`●` resize, `◆` shear, `○` rotate) always render on the **topmost layer above all other frames** with generous `44 × 44 pt` touch hit targets so overlapping boxes never block grabbing a handle.
- **Dismissible compact handle legend:** When `Edit Frames` is active, a compact single-line pill (`● Resize · ◆ Shear · ○ Rotate` + quiet `×` close button) sits neatly above the bottom `ChaosOverlayBar` (never covering the top edge of the fractal). Tapping `×` hides it; a quiet `?` icon in `ChaosOverlayBar` toggles the legend back on anytime.
- **Direct manipulation gestures:**
  - **Tap a frame:** selects that transform (`selectedTransformIndex`) and highlights its points on the fractal.
  - **Drag inside a frame:** shifts `(e, f)` smoothly in real time while rendering an instant live preview.
  - **Drag the corner resize handle (`●`)** on the selected frame: scales `(scaleX, scaleY)` around the frame's center (soft-clamped to contractive range `<= 0.95` on drag so the fractal stays crisp and bounded).
  - **Drag the top-edge diamond handle (`◆`)** on the selected frame: shears/skews the parallelogram smoothly left or right around its center.
  - **Drag the rotation stem handle (`○`)** on the selected frame: rotates the transform smoothly around its center.
  - Dragging outside any frame (or pinching with 2 fingers) continues to pan & zoom the canvas normally!

### 3.4 `ControlsPanel` (when `activeFractal == .chaos`)

1. **`ChaosPresetSection` ("Chaos Game"):**
   - Header row: `"Chaos Game"` on the left; quiet **`🎲`** (`dice`, tooltip `"Randomize"`), **`ⓘ`** (`info.circle`, opens `ChaosInfoSheet`), and **`↺`** (`arrow.counterclockwise`, tooltip `"Reset"`) icon buttons side-by-side on the right.
   - Horizontal scrollable preset pills (`Barnsley Fern`, `Sierpiński Triangle`, `Maple Leaf`, `Spiral Galaxy`, `Fractal Tree`, `Custom Sandbox`).
   - **Colouring** segmented picker: `Density` | `Transform`.
   - **Points** slider: `50k` to `2M` (step `50k`).
2. **`ChaosTransformSection` ("Transforms"):**
   - Clean single-line header: **`Transforms`** on the left, selected rule subtitle (e.g., `f₁ · Bottom-Left`) on the right.
   - Rule selector pills (`f₁ 33%`, `f₂ 33%`, …) + compact **`+`** (add copy, up to 8) and **`−`** (remove selected, min 2) buttons. Tapping a rule selects it and briefly highlights its region on the fractal.
   - **Intuitive geometric sliders:** `Probability (p)`, `Scale X`, `Scale Y`, `Rotation (°)`, `Shear`, `Shift X`, `Shift Y`.
   - **Optional collapsed `Raw Matrix (a–f)` disclosure** for users who want exact classic affine matrix coefficients.

### 3.5 `ChaosInfoSheet` (full-view guide modal)

Opened by tapping the **`ⓘ`** button beside the **`↺`** reset icon in the `Chaos Game` header:
- **The Photocopy Machine Intuition:** Explains why `f₁`, `f₂`, `f₃` aren't independent pieces — each transform is a lens that photocopies the *entire* fractal into its wireframe box and feeds the result back recursively like mirrors facing mirrors.
- **How to build your own:** Quick 3-step tip (turn on **Edit Frames**, drag/resize/rotate boxes or tap `+` to add a new copy, watch the fractal respond live).
- **Affine equations reference:** Presents $x' = a\cdot x + b\cdot y + e$ and $y' = c\cdot x + d\cdot y + f$ with a clean parameter table (`p`, `Scale`, `Rotation`, `Shear`, `Shift`).

## 4. Rendering & rules

- **GPU Compute Histogram Accumulation (`Metal`):** `chaosAccumulateKernel` runs parallel PCG32 Markov-chain walkers (20 burn-in steps) accumulating atomic hit counts and dominant rule indices into a private GPU buffer, rendered by `chaosColorFragment` with log-density tone mapping, optional selected-rule highlighting, and full Feature 3 palette + 120fps colour cycling support.
- **Progressive crystallization & instant drag preview:** Builds smoothly over ~1.5 s to `pointBudget`, then pauses the display link (`0%` idle GPU). While actively dragging a Copy Frame or slider (`isInteracting == true`), runs a crisp single-frame `~80k`-point preview (`< 1.5 ms`) and finishes crystallizing to full density on release.
- **Zoom-aware sampling & divergence guard:** Zooming in (`0.25× ... 10,000×`) scales walker steps smoothly and filters hits to the visible viewport; any diverging orbit (`|x| > 10^4 || |y| > 10^4`) resets cleanly to `(0, 0)`.
- **Auto-framed Random IFS Generator (`ChaosPreset.generateRandom()`):** Generates `3–5` contractive affine rules with area-proportional Markov weights (`max(0.08, |det|)`), simulates a quick 2,000-point bounding-box probe, and applies exact affine conjugation ($T'_k = P \circ T_k \circ P^{-1}$) so every rolled fractal frames cleanly dead-center inside the reference square `[-1, 1] × [-1, 1]`, switches `presetID = .customSandbox`, resets Chaos viewport to `1.0×`, and crystallizes live.

## 5. Edge cases

| Case | What happens |
| --- | --- |
| Existing `explorer-state.json` lacks `chaos` / `chaosView` | Decodes silently with default Barnsley Fern state and `1.0×` view. |
| User selects `Custom Sandbox` | Loads 2 clean symmetric contractive boxes and automatically enables `Edit Frames` so the user can immediately drag, rotate, and tap `+`. |
| User deletes transforms down to 2 rules | `−` button disables cleanly at `2` rules (minimum needed for an interesting IFS). |
| User adds transforms up to 8 rules | `+` button disables cleanly at `8` rules (matching GPU fixed uniform capacity). |
| User drags matrix/scale into a diverging value | Walkers reset safely to `(0, 0)` with zero NaN/crash; `↺` Reset restores clean preset parameters. |

## 6. Open questions

None — ready to draw in the prototype.
