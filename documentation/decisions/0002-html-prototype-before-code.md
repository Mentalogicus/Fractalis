# 0002: Plain HTML pages for screen prototypes

Date: 2026-12-07 · Status: accepted

## Context

Every feature in Fractalis must be drawn and reviewed visually before Swift code is written, because changing a drawing costs minutes while rewriting UI code costs much more.

## Decision

Draw all screen prototypes as self-contained **plain HTML pages** in `documentation/prototype/`, sharing one `documentation/prototype/tokens.css` file that mirrors `documentation/specifications/design-system.md`.

## Consequences

- **Easier:** Zero build step, opens in any browser, interactive sliders/buttons can be tested immediately, and any AI assistant can create and revise prototypes quickly.
- **Harder:** Prototype layout styling is HTML/CSS rather than native SwiftUI, so exact Apple chrome is approximated rather than pixel-identical.
- **Rejected alternatives:** Figma (requires a Figma account and MCP integration); SwiftUI Previews (requires scaffolding the Xcode project and writing real Swift code before the design is approved).
