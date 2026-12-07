# 0003: SwiftUI, Metal, and FractalisCore on iOS 27 and macOS 27

Date: 2026-12-07 · Status: accepted

## Context

Fractalis targets iPhone, iPad, and Mac from one codebase, requires 60 fps fractal rendering, and enforces 80% unit-test coverage on new code with Swift 6.4 strict concurrency.

## Decision

- Target minimum **iOS 27** and **macOS 27** (`Xcode 27.0`, **Swift 6.4** strict concurrency).
- Build the interface in **SwiftUI** with `@Observable` models, paired with **Metal (`MTKView`)** for GPU fractal rendering.
- Isolate all pure fractal math, coordinate rules, presets, state logic, and persistence in a local pure-Swift package (`FractalisCore`).

## Consequences

- **Easier:** One native UI codebase across iPhone, iPad, and Mac; full Apple Silicon GPU performance; zero legacy OS compatibility workarounds; millisecond headless unit tests in `FractalisCore` making 80% coverage straightforward.
- **Harder:** Users on older OS releases (iOS 26 / macOS 26 and earlier) cannot install Version 1.
- **Rejected alternatives:** Separate UIKit and AppKit interfaces (doubles UI code); CPU SwiftUI Canvas (too slow for 60 fps zoom and video); MVVM boilerplate or The Composable Architecture (adds unnecessary ceremony or third-party lock-in); older OS deployment targets (adds compatibility branches).
