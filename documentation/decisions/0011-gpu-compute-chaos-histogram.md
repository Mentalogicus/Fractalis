# ADR 0011: GPU compute histogram accumulation for Chaos Game (IFS) fractals

- **Date:** 2026-12-08
- **Status:** Accepted
- **Feature:** `documentation/specifications/chaos-game-fractals.md`

## Context

Feature 6 (**Chaos game / Markov-chain fractals**) renders up to `2,000,000` point-by-point Iterated Function System samples with progressive crystallization (~1.5 s buildup), instant live previews while dragging interactive Copy-Frame handles or sliders, full pan/pinch-to-zoom, and full compatibility with Feature 3's 8 colour palettes (including live 120fps colour cycling and Density vs By-Transform colouring).

## Decision

Implement Chaos Game rendering inside the existing Metal pipeline (`FractalShaders.metal` + `FractalMetalRenderer+Chaos.swift`) using two GPU stages backed by an offscreen private atomic histogram buffer (`MTLBuffer` of `2 × width × height` `UInt32` entries: hit count + last rule index):

1. **Compute stage (`chaosAccumulateKernel`):** Dispatches parallel independent Markov-chain walkers seeded via per-thread PCG32 PRNG (skipping 20 burn-in iterations so every point lies on the attractor). Each walker increments pixel density atomically (`atomic_fetch_add_explicit`) and records the generating rule index (`0...7`). Diverging orbits (`|x| > 10^4`) reset safely to `(0, 0)`.
2. **Colour stage (`chaosColorFragment`):** Reads the accumulated density buffer, applies logarithmic tone mapping (`log(1 + count)`), maps either Density or By-Transform through the exact same `ColorUniforms` 5-stop cyclic palette shader (with optional selected-rule highlight dimming), and runs at 120fps during live colour cycling with zero re-simulation.
3. **Progressive crystallization & instant drag preview:** Idle crystallization accumulates ~`16k` points per frame until reaching `pointBudget` then pauses the display link (`0%` idle GPU). Active Copy-Frame / slider / pan gestures clear and dispatch a single crisp `~80k`-point preview frame (`< 1.5 ms`).

## Consequences

- **Pros:** Zero CPU-to-GPU point-cloud transfer overhead, 2,000,000 points render smoothly on mobile GPUs, live colour cycling works identically across Mandelbrot, Julia, and Chaos, and Copy-Frame editing stays 60–120fps responsive.
- **Cons:** Adds one private `width × height × 8` byte histogram buffer while Chaos mode is active (~`8–16 MB` at Retina iPhone resolution, freed when unused or resized).
