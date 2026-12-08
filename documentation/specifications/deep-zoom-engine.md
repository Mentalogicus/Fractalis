# Deep zoom engine: specification

Feature 4 from [design.md](../design.md). Removes the `1e12×` zoom ceiling for both **Mandelbrot** and **Julia** sets by pairing a pure-Swift arbitrary-precision CPU reference-orbit engine (`BigFloat`) with an exponent-scaled GPU perturbation shader (using Zhuoran rebasing to eliminate minibrot glitches in a single pass), instant GPU-transformed previews during gestures, and arbitrary-precision coordinate Copy/Paste and persistence.

## 1. Goals

- Support virtually unlimited deep zoom ($10^{100}\times$, $10^{1000}\times$, and beyond) on both Mandelbrot and Julia sets with no artificial zoom ceiling.
- Keep shallow and medium zooms (`< 1e11×`) at the existing instant GPU double-float speed (with incremental pan-strip caching).
- Keep deep-zoom exploration (`>= 1e11×`) responsive at 60–120fps during gestures via instant GPU-transformed previews of the cached escape field while background reference orbits compute cancellably.
- Let users copy and paste full arbitrary-precision coordinates (including 100+ digits and deep zoom levels) directly in `CoordinatesCard`.

## 2. Data model

### 2.1 Arbitrary-precision real number (`BigFloat`)

Pure-Swift signed arbitrary-precision binary floating-point value in `FractalisCore`:

- Representation: `isNegative: Bool`, `limbs: [UInt64]` (little-endian significand normalized with MSB of top limb set, or empty for zero), `exponent: Int` (power-of-2 exponent of the LSB limb, or unbiased bit exponent), `precisionBits: Int`.
- Dynamic precision sizing: `requiredPrecisionBits(forLog10Zoom:) = max(128, ceil(log10Zoom * log2(10)) + 64)` rounded up to a multiple of `64` bits (e.g., `128` bits at `1e12×`, `448` bits at `1e100×`, `3,456` bits at `1e1000×`).
- Exact base-10 formatting (`toDecimalString(significantFractionalDigits:)`) and exact base-10 parsing (`init?(decimalString:precisionBits:)`) supporting arbitrary length decimals and scientific notation (e.g. `-0.7436438870371587...`, `1.2e-120`).
- Fast `Double` & `FloatExp` (`mantissa: Float, exponent: Int32`) conversions for GPU perturbation uniforms.

### 2.2 Zoom representation (`ZoomLevel` / `log10Zoom`)

Because IEEE-754 `Double` overflows at `~1.8e308`:

- `ViewportState` stores:
  - `centerReal: BigFloat` (clamped to `[-4.0, +4.0]`)
  - `centerImag: BigFloat` (clamped to `[-4.0, +4.0]`)
  - `log10Zoom: Double` (clamped to `>= log10(0.25) ≈ -0.60206`; **no upper cap**; finite check only)
- Convenience `zoom: Double` returns `pow(10.0, log10Zoom)` when `log10Zoom < 308.0` (for shallow-zoom formatting & backward compatibility).
- `ExplorerState` stores `juliaReal: BigFloat` and `juliaImag: BigFloat` (clamped to `[-2.0, +2.0]`) so **Explore Julia here** from a deeply zoomed Mandelbrot coordinate transfers full arbitrary precision into Julia's `c`.
- **Backward-compatible JSON persistence:**
  - `ViewportState` encodes `centerRealDecimal`, `centerImagDecimal`, and `log10Zoom` (plus legacy `zoom` when `< 1e300`).
  - Decoding an older `explorer-state.json` containing `{ "centerReal": { "hi": ..., "lo": ... }, "zoom": ... }` or `Double` `juliaReal` / `juliaImag` succeeds silently without losing saved state.

### 2.3 Reference orbit & perturbation (`ReferenceOrbit`)

Computed on a background Swift Concurrency task whenever `log10Zoom >= 11.0` (`>= 1e11×`):

- **Reference point:** Starts at the viewport center `(C_re, C_im)` (or deepest non-escaping sample among center + 4 probe points if the center escapes very quickly, improving rebasing efficiency).
- **Orbit buffer:** Array of `(Z_n.re, Z_n.im)` stored as compact GPU-ready `SIMD2<Float>` (when `log10Zoom < 30.0`, standard float32 range) or `FloatExp2` (`mantissaRe: Float, mantissaIm: Float, exp: Int32` — scaled perturbation for `log10Zoom >= 30.0` so deltas at `1e100×`, `1e1000×`, and beyond never underflow IEEE-754 `Float`!).
- **Period / escape metadata:** Stores `orbitLength` (number of valid reference iterations before `|Z_n|^2 > 16.0` or `maxIterations`).

### 2.4 Iterations scaling

- **Auto iterations:**
  $$\text{activeIterations} = \operatorname{clamp}\!\left(\operatorname{round}(200 + 180 \cdot \max(\text{log10Zoom}, 0)),\; 200,\; 500{,}000\right)$$
  Examples: `1×` (`log10 = 0`) → `200`; `1e10×` → `2,000`; `1e100×` → `18,200`; `1e1000×` → `180,200`; `1e3000×` → `500,000`.
- **Manual iterations:**
  - Range: `50` to `1,000,000`.
  - Slider uses a logarithmic scale (`log10(50) ... log10(1_000_000)`) with clean display snapping: steps of `10` (`< 1,000`), `50` (`< 10,000`), `500` (`< 100,000`), and `5,000` (`>= 100,000`).

### 2.5 Session-only deep-render state (not persisted)

| Field | Type | Default | Notes |
| --- | --- | --- | --- |
| `deepRenderProgress` | `Double?` | `nil` | `nil` when idle; `0.0...1.0` while a background reference orbit is computing |
| `isDeepZoomActive` | `Bool` | derived (`log10Zoom >= 11.0`) | Switches renderer from GPU double-float to CPU reference orbit + GPU perturbation |

## 3. Screens and components

### 3.1 `ZoomReadout` (bottom-left canvas pill)

- Formats zoom cleanly across all orders of magnitude:
  - `< 1,000×`: `1.0×`, `42.5×`, `999×`
  - `1,000×` to `999,999×`: `4,280×`, `125,000×`
  - `>= 1,000,000×`: `1.2e6×`, `2.9e10×`, `1.4e120×`, `3.7e1000×` (derived directly from `log10Zoom`, never overflows).
- Progress feedback (non-blocking, zero modal spinners):
  - When a render takes `> 150 ms`: shows the subtle 8 pt pulsing `color-primary` dot (existing behaviour).
  - When a background deep reference orbit takes `> 300 ms`: displays a compact monospaced percentage beside the zoom (e.g. `1.4e120×  45%`), fading out smoothly when the frame completes.
- `ZoomLimitToast` is **removed** (since the `1e12×` ceiling no longer exists).

### 3.2 `ControlsPanel` updates

1. **`IterationsControl`:**
   - `AutoIterationsToggle`: displays comma-formatted `activeIterations` (e.g., `18,200`).
   - `IterationsSlider`: logarithmic slider (`50` to `1,000,000`) with comma-formatted numeric readout.
2. **`CoordinatesCard`:**
   - Header row: `"Coordinates"` on left; status badge (`Copied` / `Pasted` / `Invalid`) + quiet icon-only **`PasteCoordinatesButton`** (`doc.on.clipboard`, tooltip `"Paste coordinates"`) + **`CopyCoordinatesButton`** (`doc.on.doc`, tooltip `"Copy coordinates"`) on right.
   - `Re` and `Im` rows: single-line monospaced preview:
     - Up to 14 decimal places when `requiredDecimals <= 14` (e.g. `-0.743643887037`).
     - Beyond 14 decimals: first 14 fractional digits + compact digit count suffix (e.g. `-0.74364388703715… (124d)`), always fitting cleanly on one line.
   - `Zoom` row: formatted zoom (e.g. `1.4e120×`).
   - `CopyCoordinatesButton` copies the **full arbitrary-precision** coordinates: `Re: <full>, Im: <full>, Zoom: <zoom>`.
   - `PasteCoordinatesButton` parses Fractalis format (`Re: ..., Im: ..., Zoom: ...`), complex notation, or plain pairs (up to arbitrary digit length!):
     - Updates the active fractal's `centerReal` and `centerImag` at full precision (and updates `log10Zoom` if `Zoom:` is present in the pasted string!).
     - Pushes the previous viewport onto `viewHistory` so `Step Back` undoes the jump cleanly.
     - Shows a green `Pasted` badge (`1.5 s`) or calm red `Invalid` badge (`2.0 s`).

## 4. Rules

- **Seamless automatic engine switching:**
  - `log10Zoom < 11.0`: fast direct GPU emulated double-float pass with ping-pong `.rg32Float` incremental pan-strip caching (unchanged speed & quality).
  - `log10Zoom >= 11.0`: CPU `BigFloat` reference orbit + GPU perturbation pass writing into the **same** `.rg32Float` escape-time cache texture — so all Feature 3 colour controls (8 palettes, live 120fps colour cycling, Offset/Density scrubbing, Smooth/Banded, Interior styles) continue to run at full display refresh rate with zero recomputation!
- **Perturbation & single-pass glitch elimination (Zhuoran rebasing):**
  - *Mandelbrot:* With reference orbit $Z_n$ at $C_{\text{ref}}$ and pixel offset $\Delta c = c - C_{\text{ref}}$, iterate $\delta_{n+1} = 2 Z_n \delta_n + \delta_n^2 + \Delta c$ from $\delta_0 = 0$. Whenever $|Z_n + \delta_n|^2 < |\delta_n|^2$ (or $n$ reaches the reference orbit's escape length), rebase immediately: $\delta \leftarrow Z_n + \delta_n$, reset reference index $m \leftarrow 0$.
  - *Julia:* With reference orbit $Z_n$ from $z_{\text{ref}}$ under full-precision constant $c$, iterate $\delta_{n+1} = 2 Z_n \delta_n + \delta_n^2$ from $\delta_0 = z_0 - z_{\text{ref}}$. If a pixel reaches the end of an escaping reference orbit before escaping itself, fall back cleanly to continuing from $z_n = Z_n + \delta_n$ in `float`/`floatexp` or rebasing against a non-escaping probe orbit.
- **Exponent-scaled GPU perturbation (`FloatExp`):**
  - Because `Float` underflows near $10^{-38}$ (around $10^{35}\times$ zoom), the perturbation shader represents $\delta_n$ and $\Delta c$ as `(mantissa: float2, exp: int)` (rescaling mantissa whenever $|\delta|$ drifts outside $[2^{-20}, 2^{20}]$) for `log10Zoom >= 30.0`, enabling seamless perturbation at $10^{100}\times$, $10^{1000}\times$, and beyond!
- **Instant GPU preview during gestures:**
  - While pinching, panning, or waiting for a deep reference orbit, Pass 2 (`fractalColorFragment`) applies a live affine transform (scale + translation relative to the cached escape texture's viewport) so the image smoothly tracks the user's fingers at 60–120fps with zero freeze.
  - Any new pan/zoom gesture immediately cancels any in-flight background reference orbit task and starts fresh once the gesture settles (or throttled during slow gestures).
- **Zoom out clamp:** Minimum zoom remains `0.25×` (`log10Zoom >= -0.60205999...`). Maximum zoom has **no hard cap**.
- **Explore Julia here:** Transfers full `BigFloat` Mandelbrot center into `juliaReal` / `juliaImag` (clamped to `[-2.0, +2.0]`), resets Julia to `1.0×`, switches to Julia, and closes Controls.

## 5. Edge cases

| Case | What happens |
| --- | --- |
| Existing `explorer-state.json` has legacy `DoubleFloat` / `Double` fields | Decodes seamlessly into `BigFloat` and `log10Zoom` with zero data loss. |
| User crosses `1e11×` boundary while pinching in or out | Smoothly hands off between GPU double-float and GPU perturbation with zero visual discontinuity or frame jump. |
| User zooms past `1e38×` and `1e308×` (IEEE-754 float/double limits) | Exponent-scaled `FloatExp` perturbation and `log10Zoom` keep rendering crisply into `1e1000×` and beyond with zero NaN/Inf/underflow. |
| Viewport center escapes in very few iterations (e.g. deep minibrot edge) | Reference point selector probes center + 4 surrounding points (picking the longest-escaping orbit) and Zhuoran rebasing handles secondary minibrots automatically. |
| User pinches or pans while a 2-second reference orbit is 40% done | In-flight CPU orbit task cancels immediately; canvas smoothly GPU-scales the cached frame under the user's fingers and starts computing the new target when settled. |
| User enables live colour cycling at `1e200×` zoom | Pass 2 recolours the cached `.rg32Float` escape field at 60–120fps with zero CPU orbit recomputation. |
| User pastes a 500-digit deep coordinate with `Zoom: 2.5e450×` into `CoordinatesCard` | Parses all 500 digits into `BigFloat`, pushes previous view onto history, jumps straight to that spot, and shows `Pasted` badge. |
| User pastes invalid text into `CoordinatesCard` | Viewport stays unchanged and calm red `Invalid` badge shows for 2 s. |
| User taps `Explore Julia here` at `1e50×` Mandelbrot zoom | Full 50-digit center transfers into Julia's `BigFloat` constant `c` (sliders remain usable; dragging a slider replaces `c` with the slider value). |

## 6. Open questions

None — ready to draw in the prototype.
