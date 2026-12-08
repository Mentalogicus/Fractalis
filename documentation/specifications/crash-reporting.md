# Crash reporting & diagnostics

Fractalis integrates **Sentry** (`getsentry/sentry-cocoa` pinned to exact version `9.36.1`) on iOS and macOS — chosen for first-class Apple + future Android parity — so crashes and UI hangs during exploration and TestFlight testing are captured, symbolicated, and actionable without collecting personal data or committing any secrets to git.

## 1. Goals & non-goals

### Goals
- Capture native crashes (Mach/POSIX signals, uncaught exceptions, Swift fatal errors), watchdog kills, and main-thread hangs (`> 2.0 s`) automatically on iOS and macOS.
- Attach lightweight, anonymized fractal breadcrumbs and current explorer state tags so every crash report shows what the user was doing right before the crash.
- Respect user privacy: **zero personal data** (`sendDefaultPii = false`, no IP address, no user ID, no clipboard contents, no coordinates beyond coarse zoom order of magnitude), with an explicit **Share crash reports** opt-out toggle in Controls.
- Keep local `DEBUG` Xcode runs quiet by default so development crashes do not pollute Sentry.
- Keep **zero secrets in git**: inject `SENTRY_DSN` at build time from untracked local config/environment variables, and upload dSYM debug symbols automatically during `./scripts/upload-testflight.sh` whenever Sentry upload credentials are supplied.
- Degrade gracefully to a silent no-op when `SENTRY_DSN` is missing or empty (e.g., fresh clones or CI builds).
- Provide a **Send test event** button in TestFlight / Debug builds so the developer can verify end-to-end delivery in Sentry without forcing a real crash.

### Non-goals
- Performance tracing spans, continuous profiling, or session replays (disabled to preserve zero idle overhead, battery life, and stay well inside Sentry's free 5,000 errors/month Developer quota).
- Analytics, usage telemetry, marketing identifiers, or user accounts.

## 2. Architecture & configuration

### SDK & pinning
- Swift Package dependency on `https://github.com/getsentry/sentry-apple-binaries` (`Sentry-Static` product) pinned to exact version `9.36.1` (official slim static XCFramework distribution with Swift 6.4 + Xcode 27 SDK compatibility) in `project.yml` and `Package.resolved`.
- `FractalisCore` remains pure Swift with zero third-party dependencies. `FractalisCore` defines:
  - `ExplorerState.isCrashReportingEnabled: Bool` (default `true`, persisted in `explorer-state.json` with backward-compatible decoding defaulting to `true` for older saves).
  - Pure value types `CrashDiagnosticsContext` and `CrashBreadcrumb` so all formatting, coarsening, and state-mapping logic is unit-tested in `FractalisCore` with `>= 80%` coverage.
- The `App` target wraps Sentry behind a small `@MainActor` service `CrashReportingService` that starts, updates context/breadcrumbs, sends test events, or stops Sentry (`SentrySDK.close()`) immediately when the user toggles the switch.

### Build-time DSN & environment rules
- `Info.plist` key `FractalisSentryDSN` is populated at build time from an optional build setting `FRACTALIS_SENTRY_DSN` (sourced from an untracked local file `Config/LocalSecrets.xcconfig` if present, or passed via `SENTRY_DSN` environment variable in `./scripts/upload-testflight.sh`).
- `Config/LocalSecrets.xcconfig` is listed in `.gitignore` and never committed.
- **Activation matrix:**

| Build type | `FractalisSentryDSN` present | `isCrashReportingEnabled` | Sentry SDK active? |
| --- | --- | --- | --- |
| Release / TestFlight | Yes | `true` | **Yes** (`environment = "testflight"` or `"production"`) |
| Release / TestFlight | Yes | `false` | **No** (`SentrySDK.close()`) |
| Release / TestFlight | No / empty | Any | **No** (silent no-op) |
| Debug (local Xcode) | Yes | `true` | **No** by default; activates only if `FRACTALIS_ENABLE_SENTRY_IN_DEBUG=1` is set in scheme env |

- `environment` is auto-detected:
  - `DEBUG` build -> `"debug"`
  - Release build with TestFlight sandbox receipt (`appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"`) -> `"testflight"`
  - Otherwise -> `"production"`

### dSYM symbolication
- `./scripts/upload-testflight.sh` checks for `SENTRY_AUTH_TOKEN`, `SENTRY_ORG`, and `SENTRY_PROJECT` after `xcodebuild archive` succeeds.
- When all three are set, it uploads the `.xcarchive/dSYMs` directory using Sentry CLI (`sentry debug-files upload` / `sentry-cli debug-files upload`) so every TestFlight crash displays exact Swift file names and line numbers.
- If those env vars are unset, the TestFlight upload still succeeds with a friendly note explaining how to enable symbol upload.

## 3. Privacy, breadcrumbs & state context

### Strict zero-PII rules
- `options.sendDefaultPii = false`
- `options.enableTracing = false` (`tracesSampleRate = nil`)
- `options.enableAppHangTracking = true` with `appHangTimeoutInterval = 2.0`
- `options.enableWatchdogTerminationTracking = true`
- `options.enableAutoBreadcrumbTracking = false` (only Fractalis's explicit anonymized breadcrumbs are recorded, preventing accidental capture of view hierarchy text or clipboard strings).
- No exact deep-zoom coordinates, no clipboard text, no file paths, and no device names are ever attached.

### State tags (updated on Explorer state changes)
| Tag key | Example values | Notes |
| --- | --- | --- |
| `fractal.kind` | `mandelbrot`, `julia`, `chaos` | Active fractal tab |
| `fractal.zoom_bucket` | `1x`, `10^2x`, `10^15x`, `10^100x` | Coarse order of magnitude only |
| `fractal.palette` | `nebula`, `solarFlare`, … | Active palette ID |
| `fractal.coloring` | `smooth`, `banded` | Palette colouring mode |
| `fractal.linked_julia` | `true`, `false` | Whether Mandelbrot→Julia mode is active |
| `chaos.preset` | `barnsleyFern`, `customSandbox`, … | Present when `fractal.kind == chaos` |
| `chaos.rules_count` | `2`…`8` | Present when `fractal.kind == chaos` |
| `chaos.editing_frames` | `true`, `false` | Present when `fractal.kind == chaos` |

### Anonymized breadcrumbs (ring buffer, max 50)
Recorded with category `"explorer"` and level `.info` on discrete user actions (never per-frame during continuous slider drags or pan/pinch gestures):
- `Switch fractal` (`to: mandelbrot | julia | chaos`)
- `Select palette` (`id`)
- `Toggle linked Julia` (`active: true | false`)
- `Select Chaos preset` (`id`)
- `Randomize Chaos` (`rules: count`)
- `Add Chaos rule` / `Remove Chaos rule` (`rules: count`)
- `Toggle Edit Frames` (`active: true | false`)
- `Reset view` / `Step back`
- `Toggle controls` (`open: true | false`)

## 4. Controls UI (`DiagnosticsSection`)

A compact **Diagnostics** section appears at the bottom of `ControlsPanel` (across Mandelbrot, Julia, and Chaos tabs):

1. **Section header:** `Diagnostics`
2. **Primary toggle row:**
   - Label: `Share crash reports`
   - Native `Toggle` tinted with `DesignTokens.Colors.primary` bound to `viewModel.state.isCrashReportingEnabled`.
   - Toggling OFF immediately calls `SentrySDK.close()` and persists `false`. Toggling ON immediately starts Sentry (when configured) and persists `true`.
3. **Privacy caption (section footer):**
   - `"Anonymous crash logs and fractal mode only. Never includes personal data."`
4. **Verification row (TestFlight & Debug builds only; hidden in App Store production builds):**
   - Button: `Send test event` (`paperplane` icon), disabled when `Share crash reports` is OFF or Sentry DSN is unconfigured (with subtle status caption `"Not configured"` if DSN is absent).
   - Tapping calls `CrashReportingService.sendTestEvent()` (sends a harmless `.info` message `"Fractalis test diagnostic event"` with current state tags) and shows a brief inline status badge (`Sent` in `DesignTokens.Colors.success` for 2.0 s, or `Unavailable` in `DesignTokens.Colors.error` if SDK is inactive).

## 5. Companion Chaos stability hardening

While shipping crash reporting in the next TestFlight build, also harden the two crash-prone Chaos UI/renderer spots identified during code audit:
1. Replace `ForEach(...indices, id: \.self)` direct array subscripting in `ChaosCopyFramesOverlay` and `ChaosControls` with bounds-safe indexed iteration (`Array(chaos.transforms.enumerated())` keyed by rule `id` + safe guards) so shrinking rules via `−` or `🎲` Randomize never triggers an out-of-range fatal error.
2. Dispatch `onChaosPointsChanged` asynchronously onto the next `MainActor` turn instead of mutating `@Observable` `ExplorerViewModel` synchronously inside `MTKViewDelegate.draw(in:)`.

## 6. Acceptance criteria

- [ ] `ExplorerState.isCrashReportingEnabled` defaults to `true`, persists across launches, and decodes legacy pre-Diagnostics JSON files with `true`.
- [ ] `CrashDiagnosticsContext` and `CrashBreadcrumb` formatting/bucketing have unit tests in `FractalisCoreTests` with `>= 80%` coverage.
- [ ] Sentry SDK (`9.36.1` exact) compiles cleanly on iOS 27 and macOS 27 under Swift 6.4 strict concurrency with warnings as errors.
- [ ] `gitleaks detect --source .` reports zero leaks (no DSN or auth token anywhere in git).
- [ ] `Diagnostics` section appears cleanly at the bottom of `ControlsPanel` in Mandelbrot, Julia, and Chaos modes, matching the approved prototype.
- [ ] Tapping `Send test event` in TestFlight delivers a test event to the Sentry dashboard with exact app version, build number, OS, and anonymized fractal tags.
- [ ] `./scripts/upload-testflight.sh` injects `SENTRY_DSN` at build time and uploads dSYMs when `SENTRY_AUTH_TOKEN`/`SENTRY_ORG`/`SENTRY_PROJECT` are present.
