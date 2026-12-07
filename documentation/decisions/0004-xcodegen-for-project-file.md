# 0004: Generate the Xcode project with XcodeGen

Date: 2026-12-07 · Status: accepted

## Context

Hand-edited `.xcodeproj/project.pbxproj` files produce noisy diffs, frequent merge conflicts, and fragile edits when files are added or reorganized by developers or AI assistants.

## Decision

Define all Xcode targets, build settings, and strict warning flags in `project.yml` and generate the `.xcodeproj` with **XcodeGen `2.46.0`** (pinned in `mise.toml`).

## Consequences

- **Easier:** Clean, human-readable project configuration, zero `.pbxproj` merge conflicts, and reliable file additions by AI assistants.
- **Harder:** Contributors must have XcodeGen installed (handled automatically by `mise`) and run `xcodegen generate` after changing `project.yml`.
- **Rejected alternatives:** Hand-maintained `.xcodeproj` committed directly to git (brittle XML format and painful diffs).
