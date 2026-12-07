# Fractalis: documentation

Everything written before code: the design, the specifications the app is built from, and
the decisions behind them.

| Section | What it holds |
| --- | --- |
| [Design](design.md) | Goals, users, platforms, architecture, features and build order |
| [Specifications](specifications/) | One per feature, precise enough to draw screens and write code from; `tools.md` for the tools of each platform; `design-system.md` for how every screen looks |
| [Decisions](decisions/) | One record per significant choice: context, decision, consequences |
| [Prototype](prototype/) | The screens, drawn before they are built |

```mermaid
flowchart LR
  Decisions --> Specifications --> Prototype --> Code
  Code -. "a new question" .-> Specifications
```

Choices are recorded as decisions, specifications follow from them, screens are drawn from
the specifications, and code follows the approved screens. When code needs an answer the
specification does not give, the specification is updated first.
