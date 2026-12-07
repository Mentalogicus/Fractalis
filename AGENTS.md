# Fractalis: instructions for AI assistants

Fractalis is a fast, 100% on-device fractal explorer for fractal, math, and digital-art enthusiasts, featuring live parameter play, virtually unlimited arbitrary-precision deep zoom, Mandelbrot-to-Julia linked exploration, chaos-game (Markov-chain) fractals, and progressive zoom video export. Platforms: iOS (iPhone and iPad) and macOS (minimum iOS 27 / macOS 27).

Read `documentation/design.md` first. Tools and versions: `documentation/specifications/tools.md`.
How screens look: `documentation/specifications/design-system.md`.

## The process

Every new feature or change of behaviour follows four steps, in order. An idea from the user,
however detailed, starts at step 1, never at code.

1. **Specify.** Interview the user one question at a time, each with a recommended answer,
   until no part of the feature is left assumed. Then write or update
   `documentation/specifications/<feature>.md`.
2. **Draw.** Draw the new or changed screens in the prototype (plain HTML pages in
   `documentation/prototype/`, one page per screen, sharing `documentation/prototype/tokens.css`),
   following `documentation/specifications/design-system.md`. Show them to the user and revise
   until the user approves them.
3. **Decide.** Record each significant choice made on the way (a tool, an architecture
   change, a rule) as `documentation/decisions/NNNN-<title>.md`.
4. **Code.** Build what the approved specification and screens describe, and only that, with
   tests and all checks passing. When the code needs an answer the specification does not give,
   go back to step 1 for that answer.

A small fix that changes neither behaviour nor screens (a typo, a bug against the
specification) goes straight to step 4.

### Why

- **Design bugs are the costliest bugs.** A wrong idea that reaches the code is expensive to
  find and to undo. The interview forces each decision into the open while changing it
  costs one sentence.
- **People decide by seeing.** A user who asked for something in the specification may not
  like it once it is drawn. A drawing is cheap to throw away; code is not. Reviewing screens
  before coding saves time and tokens.
- **Iterative, not one big plan.** Only the big picture and the next feature are specified
  ahead; each later feature goes through the four steps when its turn comes. The next
  feature is the first unbuilt one in the build order of `documentation/design.md`, or the
  open issue labelled `needs specification` that the user picks.

## Layout

| Folder | What it holds |
| --- | --- |
| `documentation/` | Design, specifications, decisions, and HTML screen prototypes |
| `FractalisCore/` | Pure-Swift package for fractal math, arbitrary-precision logic, state, and JSON storage |
| `App/` | Shared SwiftUI and Metal iOS/macOS app targets and design tokens |
| `project.yml` | XcodeGen project definition (generates `Fractalis.xcodeproj`) |
| `mise.toml` | Exact pinned versions of CLI tools (`xcodegen`, `swiftlint`, `gitleaks`) |

## Commands

- Install pinned CLI tools: `mise install`
- Generate Xcode project: `xcodegen generate`
- Run `FractalisCore` unit tests with coverage: `swift test --package-path FractalisCore --enable-code-coverage`
- Format and lint: `swift format lint --recursive FractalisCore App` and `swiftlint --strict`
- Scan for leaked secrets: `gitleaks detect --source .`

## House rules

- **Exact versions.** Every tool and library is pinned to an exact version (`mise.toml` and `Package.resolved`), never `latest` or a range; updates go through a pull request, one tool per pull request, so a failure points to a single cause.
- **Strictest checks.** The strictest mode of every compiler and checker (Swift 6.4 strict concurrency, SwiftLint, warnings treated as errors) is on from the first line of code; any comment that silences a checker names the rule and says why the code is correct.
- **Tests and coverage.** Every feature ships with tests against its specification, every bug fix adds a regression test, new code in a pull request reaches at least 80% unit-test coverage, and all local checks pass before opening a pull request.
- **A branch and a pull request for every change**, even a one-line fix; nothing committed directly to `main`; branches start from an up-to-date `main`.
- **No secrets in code.** Never commit secrets, passwords, API keys, signing certificates, or sensitive credentials to the repository; keep local `gitleaks` secret scanning enabled to block leaks.
