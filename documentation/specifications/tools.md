# Tools

The tools of each part of Fractalis, with their exact versions and the reasons for each choice.

## 1. Rules for tools

- A tool is added, replaced or removed with a decision record in `documentation/decisions/`,
  and this document is updated in the same change.
- Every CLI tool version is pinned to an exact version in `mise.toml` (managed by `mise 2026.10.19`),
  and Swift Package Manager dependencies are pinned to exact versions in `Package.resolved`.
  Updates go through one pull request per tool.

## 2. Shared

| Topic | Choice | Version | Why | Rejected |
| --- | --- | --- | --- | --- |
| Repository layout | Single repository (`FractalisCore/`, `App/`, `project.yml`, `documentation/`) | | Shared native codebase for iOS and macOS with zero multi-repo overhead | Separate repos per platform (unnecessary duplication for a shared SwiftUI/Metal app) |
| Prototype | Plain HTML pages in `documentation/prototype/` | | Fast, interactive, zero build step, opens in any browser, easy to throw away and revise before writing Swift | Figma (requires account and MCP setup); SwiftUI Previews (already requires Xcode project and real code) |
| Backend | Skipped (100% on-device) | | All rendering, arbitrary-precision math, storage, and video export run locally on Apple Silicon with zero server cost | Custom backend server (adds hosting cost, accounts, and latency) |
| Database | Skipped (no backend) | | No server database needed; local app data uses JSON files | Server-side Postgres/SQLite (no backend) |
| Backend tests | Skipped (no backend) | | No server to test | API integration suite (no backend) |
| Authentication | Skipped (no accounts in v1) | | Offline-only exploration needs no sign-in | Apple/Google auth (unneeded without server/sync) |
| Hosting | Skipped (no backend or web app) | | Native Apple apps distributed through TestFlight and App Store | Cloud hosting (no server) |
| Version pinning | `mise` (`mise.toml`) + `Package.resolved` | `2026.10.19` | Already installed on the developer's Mac; pins exact CLI tool versions cleanly | `asdf` (slower, not installed); unpinned Homebrew installs (drift over time) |
| Checks | Local git hooks (format, lint, build, unit tests, 80% new-code coverage, secret scan) | | Fast local feedback before code leaves the Mac; matches the developer's current local-first workflow | Cloud CI on every PR (deferred for now to keep workflow local) |
| Continuous integration | Skipped for now (local hooks only) | | Avoids cloud macOS runner overhead while keeping full automated checks locally; GitHub Actions can be added later | GitHub Actions, Xcode Cloud (deferred until needed) |
| Secret scanning | `gitleaks` in local git hooks + no-secrets rule in `AGENTS.md` | `8.30.1` | Sub-second local scan prevents leaking signing keys or tokens into a public MIT repo | Skipping secret scanning (small cost, high safety value) |
| Releases | Semantic Versioning (`0.1.0` TestFlight, `1.0.0` App Store) with git tags | | Clear, predictable release numbering tied to git history | Date-based versioning (less clear for breaking vs. feature changes) |

## 3. Apple platforms (iOS & macOS)

| Topic | Choice | Version | Why | Rejected |
| --- | --- | --- | --- | --- |
| Devices | iPhone, iPad, and native Mac | | Touch pinch-to-zoom on mobile/tablet plus big-screen speed for extreme zoom and video export on Mac | Apple Watch, Home Screen widgets (out of scope for v1) |
| Minimum OS versions | iOS 27 and macOS 27 | `27.0` | Matches Xcode `27.0` (`27A266a`); zero backwards-compatibility workarounds and full access to modern SwiftUI/Metal APIs | iOS 26 / macOS 26, iOS 18 / macOS 15 (extra compatibility branches not needed for v1) |
| UI framework | SwiftUI + Metal (`MTKView`) | Xcode `27.0` | One shared native SwiftUI codebase across iPhone, iPad, and Mac; Metal delivers 60 fps GPU fractal rendering | Separate UIKit/AppKit (doubles UI work); CPU SwiftUI Canvas (too slow for 60 fps deep zoom and video) |
| Project file | XcodeGen (`project.yml`) | `2.46.0` | Already installed; eliminates fragile `.pbxproj` merge conflicts and makes project updates clean for AIs | Hand-edited `.xcodeproj` (brittle XML diffs and merge conflicts) |
| Architecture | Plain SwiftUI with `@Observable` models + local `FractalisCore` Swift Package | Swift `6.4` | Isolates pure math, state, and coordinate logic in `FractalisCore` for millisecond unit tests and high coverage without third-party lock-in | MVVM (extra boilerplate); The Composable Architecture (heavy third-party dependency) |
| Swift concurrency | Swift 6.4 strict concurrency mode | `6.4` | Protects multi-threaded arbitrary-precision CPU calculations and GPU rendering from data races from line one | Swift 5 language mode (hides concurrency bugs until runtime) |
| Dependencies | Swift Package Manager (SPM) | Built into Xcode `27.0` | Native to Xcode and Swift; zero external package manager needed | CocoaPods, Carthage (legacy overhead) |
| Local storage | Plain JSON files (`Codable`) in Application Support | Built into Swift `6.4` | Human-readable, zero database migrations, handles long arbitrary-precision coordinate strings naturally, trivially unit-testable | SwiftData (container/migration overhead); SQLite/GRDB (overkill for bookmarks and session state) |
| Sync | Skipped (offline-only in v1) | | 100% on-device with no server or cloud sync in Version 1 | iCloud CloudKit sync (deferred to post-v1) |
| Networking | Skipped (offline-only in v1) | | No backend API calls in Version 1 | `URLSession`, OpenAPI client (no server) |
| Apple services | None in v1 (standard Photos/Files export permissions only for Features 6 & 7) | | No accounts, cloud sync, push notifications, or in-app purchases needed | Sign in with Apple, iCloud, StoreKit (not in v1 scope) |
| Unit tests | Swift Testing | Built into Swift `6.4` | Modern, expressive built-in Swift test framework; runs headlessly on `FractalisCore` in milliseconds | XCTest (older boilerplate syntax) |
| UI tests | None for now | | Focuses v1 testing on fast, deterministic unit tests in `FractalisCore` (80% new-code coverage); XCUITest can be added later | XCUITest, snapshot tests (slower to maintain early in v1) |
| Lint and format | `swift format` (built-in) + SwiftLint | Swift `6.4` / `0.65.1` | Official Swift formatter plus strict SwiftLint rules with warnings treated as errors | Formatting by hand (inconsistent diffs) |
| Distribution | TestFlight (beta) + iOS & Mac App Store via `xcodebuild` CLI | Built into Xcode `27.0` | Automated CLI archive & upload with App Store Connect API key outside the repo (zero Fastlane/Ruby overhead) | Fastlane (extra Ruby toolchain); direct notarized DMG (separate pipeline); manual Organizer-only clicks |
| Crash reporting | Sentry (`getsentry/sentry-apple-binaries`) | `9.36.1` | Official slim static XCFramework package for iOS & macOS (avoids downloading 7 unused binary variants); future Android parity; zero-PII crash & hang capture; free solo Developer tier (5k errors/mo, unlimited apps); build-time DSN & dSYM upload with zero secrets in git | Apple MetricKit only (no Android support); Firebase Crashlytics (pulls in Google/Firebase ecosystem) |
| Localization | Apple String Catalogs (`.xcstrings`), English in v1 | Built into Xcode `27.0` | Native Xcode format; starts in English and makes adding French or other languages later clean without rewriting views | Hardcoded strings (painful to localize later) |
