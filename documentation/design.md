# Fractalis: design

Fractalis is a fast, native fractal explorer for iOS and macOS built for fractal, math, and digital-art enthusiasts. Inspired by classic desktop fractal explorers, it lets users explore multiple fractal families interactively, tweak their parameters in real time, zoom far beyond standard 64-bit floating-point limits using arbitrary-precision arithmetic, discover Julia sets directly from the Mandelbrot boundary, draw point-by-point chaos-game (Markov-chain) fractals such as the Barnsley fern, and export crisp still images and progressive zoom-in videos — all 100% on-device with no server.

## Goals

- Render fractals fast and smoothly so panning, zooming, and parameter tweaking feel immediate.
- Support virtually unlimited deep zoom ($10^{100}\times$, $10^{1000}\times$, and beyond) using arbitrary-precision big numbers and perturbation theory.
- Explore multiple fractal families, including escape-time fractals (Mandelbrot, Julia, Burning Ship, Tricorn, Multibrot, Newton) and point-by-point chaos-game (Markov-chain) fractals such as the Barnsley fern.
- Provide an interactive Mandelbrot-to-Julia mode where picking a point along the Mandelbrot border draws its corresponding Julia set.
- Export high-resolution still images and smooth progressive zoom videos toward any selected deep-zoom point.
- Run entirely on-device with zero server dependency, accounts, or hosting costs.

## Users

Fractal, math, and digital-art enthusiasts (public release, with the author as user #1). People use Fractalis casually on iPhone and iPad with touch gestures for zooming and panning, and at a desk on macOS for large-screen exploration, extreme deep zoom, and fast video export.

## Platforms

| Platform | Role |
| --- | --- |
| iOS (iPhone & iPad) | Touch-first fractal exploration with pinch-to-zoom, panning, parameter play, and image/video export |
| macOS | Large-screen exploration, extreme deep-zoom rendering, and fast progressive zoom video export, sharing the native codebase with iOS |

## Architecture

Fractalis is 100% on-device with no backend server. A shared native UI drives a GPU rendering engine for fast interactive drawing and a CPU arbitrary-precision engine for reference orbits at extreme zoom depths. Bookmarks are stored locally on the device, and images and zoom videos are rendered and encoded locally.

```mermaid
flowchart LR
  UI["UI (iOS & macOS)"] --> GPU["GPU Fractal Renderer"]
  UI --> BigNum["CPU Arbitrary-Precision Engine"]
  BigNum --> GPU
  UI --> Storage["Local Bookmark Storage"]
  GPU --> Export["On-Device Image & Video Exporter"]
```

## Features

### Interactive fractal explorer

Lets the user explore the Mandelbrot and Julia sets with fast GPU rendering, smooth panning and zooming, live parameter controls (iterations and Julia presets/sliders), a distraction-free Pure Canvas mode, and automatic state restoration. Additional escape-time fractals (Burning Ship, Tricorn, Multibrot, and Newton) will be added in a follow-up fractal-library expansion. Specification: `specifications/interactive-fractal-explorer.md`.

### Colour palettes

Provides 8 built-in cyclic colour palettes with smooth or banded colouring, interior presets, manual offset and logarithmic density controls, and live animated colour cycling so fractals look vivid at every zoom level. Specification: `specifications/colour-palettes.md`.

### Deep zoom engine

Removes the standard 64-bit `double` zoom ceiling (around $10^{12}\times$) for both Mandelbrot and Julia sets by combining arbitrary-precision `BigFloat` reference orbits on the CPU with exponent-scaled perturbation rendering (and single-pass Zhuoran rebasing) on the GPU, enabling fast, virtually unlimited deep zoom ($10^{100}\times$, $10^{1000}\times$, and beyond). Specification: `specifications/deep-zoom-engine.md`.

### Mandelbrot to Julia mode

Lets the user pick or drag a point near the border of the Mandelbrot set and immediately see the corresponding Julia set drawn for that coordinate. Specification: `specifications/mandelbrot-to-julia-mode.md`.

### Chaos game (Markov-chain) fractals

Draws point-by-point Iterated Function System fractals — starting with the Barnsley fern and similar classics (such as the Sierpiński triangle and maple leaf) — and lets the user adjust the transformation numbers and probabilities to reshape the result. Specification: `specifications/chaos-game-fractals.md`.

### Crash reporting & diagnostics

Integrates Sentry (`sentry-cocoa`) with zero personal data, anonymized fractal breadcrumbs and state tags, an opt-out **Share crash reports** toggle in Controls, and build-time DSN + automatic dSYM symbolication on TestFlight builds. Specification: `specifications/crash-reporting.md`.

### Bookmarks and still-image export

Lets the user save favourite zoomed locations, fractal types, parameters, and palettes locally to revisit later, and export crisp high-resolution still images. Specification: not yet specified.

### Zoom video export

Renders and exports a smooth progressive zoom-in video from a wide view all the way into any user-selected zoomed spot, including extreme deep-zoom targets. Specification: not yet specified.

## Version 1 and later

| In version 1 | Later |
| --- | --- |
| Interactive fractal explorer | Custom user-typed math formulas (adds a formula parser and safe shader compilation) |
| Colour palettes (built-in + smooth colouring) | Custom colour-palette editor (building palettes from scratch can wait until core presets are proven) |
| Deep zoom engine (arbitrary-precision big numbers) | 3D fractals such as Mandelbulb (requires a separate ray-marching renderer) |
| Mandelbrot to Julia mode | Online sharing and community spot gallery (would require a backend server and moderation) |
| Chaos game (Markov-chain) fractals | iCloud sync across devices and additional platforms such as Web or Android (keep v1 single-ecosystem and offline-only) |
| Bookmarks and still-image export | |
| Zoom video export | |

## Build order

1. Interactive fractal explorer (built).
2. TestFlight beta distribution (iOS — next, so builds can be tested on a real iPhone).
3. Colour palettes.
4. Deep zoom engine.
5. Mandelbrot to Julia mode.
6. Chaos game (Markov-chain) fractals.
7. Bookmarks and still-image export.
8. Zoom video export.
