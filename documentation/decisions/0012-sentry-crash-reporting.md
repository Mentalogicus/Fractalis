# 0012: Sentry for cross-platform crash reporting with build-time DSN & dSYM upload

- **Date:** 2026-12-08
- **Status:** Accepted
- **Related issue:** `#20` (`Crash reporting & diagnostics`)
- **Specification:** `documentation/specifications/crash-reporting.md`

## Context

Fractalis is distributed to real iOS devices via TestFlight and may expand to Android in the future. Relying solely on Apple MetricKit or manual `.ips` log extraction would not work on Android and makes diagnosing crashes during testing slow. We need automatic, symbolicated crash reporting with minimal overhead, zero personal data collection, zero secrets committed to git, and a free tier suited to a solo developer with multiple personal apps.

## Decision

1. **Use Sentry (`getsentry/sentry-apple-binaries`, `Sentry-Static` pinned to exact version `9.36.1`)** for iOS and macOS crash and hang reporting:
   - First-class iOS, macOS, and future Android support under one dashboard.
   - Free Developer tier supports 1 solo developer, unlimited apps/projects, and a hard-capped 5,000 errors/month with zero risk of surprise overage charges.
   - Lighter, cleaner SDK footprint than Firebase Crashlytics without pulling in the Google/Firebase ecosystem.
2. **Strict privacy & low overhead:**
   - `sendDefaultPii = false`, tracing and session replay disabled, auto-breadcrumbs disabled.
   - Only explicit anonymized explorer breadcrumbs and coarse state tags (active fractal, zoom order of magnitude, palette, Chaos preset/rule count) are attached.
   - Enabled by default in TestFlight/Release with an explicit **Share crash reports** opt-out toggle in Controls; disabled by default in local `DEBUG` builds.
3. **Zero secrets in git:**
   - `SENTRY_DSN` is never committed to the repository; it is injected at build time from an untracked local `Config/LocalSecrets.xcconfig` or environment variable (`SENTRY_DSN`) into `Info.plist` (`FractalisSentryDSN`). If absent, crash reporting gracefully stays a no-op.
   - dSYM symbol files are uploaded automatically from `./scripts/upload-testflight.sh` when `SENTRY_AUTH_TOKEN`, `SENTRY_ORG`, and `SENTRY_PROJECT` are provided in the environment.

## Consequences

- `App` takes its first third-party Swift Package dependency (`sentry-cocoa` exact `9.36.1`), while `FractalisCore` remains 100% pure Swift with zero external dependencies.
- Fresh repository clones and CI builds work cleanly without Sentry credentials (graceful no-op).
- TestFlight builds receive real-time symbolicated stack traces with exact Swift file names, line numbers, and anonymized fractal context right in Sentry.
