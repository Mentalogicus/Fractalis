# Design system

How every screen of Fractalis looks. Every screen drawn in the prototype and built in the iOS and macOS apps follows this document; a change to it is a decision record.

## 1. The look

Calm, contemplative, and space-like — a quiet cosmic observatory for drifting through infinite mathematics. Controls stay minimal, translucent, and unobtrusive so the fractal canvas is always the star of the screen, avoiding both sterile white-box chrome and cluttered scientific toolbars.

## 2. Named styles

The named styles below are defined in two places kept in 1-to-1 sync with this document:
- **HTML prototypes:** `documentation/prototype/tokens.css` (CSS custom properties with `@media (prefers-color-scheme: dark)`).
- **iOS & macOS app:** `App/DesignSystem/DesignTokens.swift` (SwiftUI semantic colour, typography, spacing, and corner constants backed by Asset Catalog light/dark colour sets).

### 2.1 Colours

Every text/background pair is verified at 5.3:1 contrast or higher (passing WCAG AA 4.5:1) in both Light and Dark modes.

| Name | Light | Dark | Used for |
| --- | --- | --- | --- |
| `color-background` | `#F8F6FC` | `#0B0915` | Base canvas and window background |
| `color-surface` | `#FFFFFF` | `#151126` | Floating panels, sheets, inspector cards |
| `color-border` | `#DED6F0` | `#2E254B` | Subtle dividers and outlines |
| `color-text-primary` | `#191229` | `#F3EFFA` | Primary labels and headings |
| `color-text-secondary` | `#594D78` | `#AFA3CC` | Secondary labels, hints, metadata |
| `color-primary` | `#6D3EC7` | `#B794F6` | Main buttons, active controls, highlights (Nebula Violet) |
| `color-on-primary` | `#FFFFFF` | `#120C22` | Text and icons on primary buttons |
| `color-primary-tint` | `#EDE7FA` | `#271D45` | Active pills and subtle selection fills |
| `color-error` | `#C42B23` | `#F78C86` | Interface errors and destructive actions (delete) |
| `color-on-error` | `#FFFFFF` | `#1F0807` | Text and icons on error buttons |
| `color-success` | `#1A7A4C` | `#6EE7A8` | Success messages (saved, exported) |
| `color-on-success` | `#FFFFFF` | `#071F14` | Text and icons on success badges |

### 2.2 Typography

Uses Apple's system font (**San Francisco**) for interface copy and **SF Mono** (fixed-width digits) for live coordinates, iteration counts, and zoom readouts so numbers do not jitter while zooming.

| Name | Font | Size | Weight | Used for |
| --- | --- | --- | --- | --- |
| `text-title` | San Francisco | 24 pt | Semibold | Screen and sheet titles |
| `text-heading` | San Francisco | 17 pt | Semibold | Section headers and panel titles |
| `text-body` | San Francisco | 15 pt | Regular | Primary labels and descriptions |
| `text-caption` | San Francisco | 13 pt | Regular | Secondary labels and hints |
| `text-numeric` | SF Mono | 13 pt | Medium | Live coordinates, parameters, zoom factor |

### 2.3 Spacing and corners

| Name | Value | Used for |
| --- | --- | --- |
| `spacing-xs` | 4 pt | Tight spacing between icon and label |
| `spacing-sm` | 8 pt | Spacing inside controls and compact rows |
| `spacing-md` | 16 pt | Standard padding inside panels and between groups |
| `spacing-lg` | 24 pt | Outer breathing room around floating panels |
| `radius-sm` | 8 pt | Buttons, pills, and input fields |
| `radius-md` | 12 pt | Floating controls and cards |
| `radius-lg` | 16 pt | Sheets and inspector overlays |

## 3. Rules

- **Named styles only.** Screens use the named styles above, never raw colours, font sizes, or spacings.
- **The same names in the drawings and in the code.** Every component drawn in the prototype carries the exact name it will have in SwiftUI (for example `PrimaryButton`, `ParameterSlider`, `ZoomReadout`).
- **Light and dark mode**, following the iOS and macOS system setting.
- **Readable text:** every text label passes WCAG level AA (at least 4.5 to 1 contrast) against its background in both light and dark modes.
- **Red only for problems, green for success:** in the interface (buttons, labels, alerts), red is reserved for errors and destructive actions (such as delete) and green for success feedback. Fractal canvases and colour palettes remain free to use any colour.
- **Platform guidelines:** follow Apple's Human Interface Guidelines for interaction habits and ergonomics on iOS and macOS (minimum 44 pt touch targets on iOS, standard navigation gestures, native Mac menus and shortcuts), with Fractalis's calm cosmic aesthetic on top. Each deliberate departure has a decision record.
- **The app remembers where the user was:** state restoration keeps the user's current fractal, location, zoom, parameters, and panel state across app switches and restarts; each feature's specification states exactly what its screens remember.
