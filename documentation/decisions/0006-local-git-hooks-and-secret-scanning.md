# 0006: Local git hooks for checks and secret scanning

Date: 2026-12-07 · Status: accepted

## Context

Fractalis enforces strict formatting, linting, warnings-as-errors compilation, 80% unit-test coverage on new code, and protection against leaking secrets or signing keys into a public MIT repository, while keeping the current workflow fast and local on the developer's Mac.

## Decision

Run automated checks locally via **git hooks** (no cloud CI provider for now):
- Formatting (`swift format` from Swift 6.4) and linting (**SwiftLint `0.65.1`**)
- Build and **Swift Testing** unit tests with **80% unit-test coverage** enforcement on new code
- Secret scanning (**Gitleaks `8.30.1`**) blocking pushes if secrets, passwords, signing keys, or sensitive tokens appear, backed by a no-secrets house rule in `AGENTS.md`.

## Consequences

- **Easier:** Fast native Apple Silicon test runs with zero cloud macOS runner minute limits or external CI configuration overhead, while still catching leaks and regressions before code reaches GitHub.
- **Harder:** Pull requests on GitHub will not display remote CI status badges until a cloud CI provider is added later, and contributors must enable the local hooks on their machine.
- **Rejected alternatives:** GitHub Actions and Xcode Cloud (deferred until remote PR gating or automated TestFlight builds are desired); skipping secret scanning (unsafe for a public MIT repository).
