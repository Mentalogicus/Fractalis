# 0001: Target iOS and macOS, 100% on-device

Date: 2026-12-07 · Status: accepted

## Context

Fractalis needs smooth interactive fractal rendering, extreme arbitrary-precision deep zoom, and progressive zoom video export for fractal enthusiasts on touch devices and desktops, without server hosting costs or account friction in Version 1.

## Decision

Build Fractalis as a 100% on-device native app targeting **iOS (iPhone and iPad)** and **macOS**, with no backend server, no accounts, and no cloud sync in Version 1.

## Consequences

- **Easier:** Zero hosting cost, offline-by-default, full access to Apple Silicon CPU and Metal GPU speed for deep zoom and local video encoding, and one shared native codebase across iPhone, iPad, and Mac.
- **Harder:** Android, Windows, Linux, and web users cannot run Version 1, and bookmarks do not sync across devices until a later version adds iCloud or another sync layer.
- **Rejected alternatives:** Web (slower GPU deep zoom and video encoding); Android/Windows/Linux in v1 (multiplies codebases before the core engine is proven); custom backend server (adds cost, auth, and maintenance without helping core exploration).
