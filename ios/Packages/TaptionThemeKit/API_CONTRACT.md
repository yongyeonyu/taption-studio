# TaptionThemeKit API contract

`TaptionThemeKit` is the UI-free source package for authored editor-theme data,
Taption design tokens and deterministic visual-state calculations. It may use
Foundation value types only and must not import SwiftUI, UIKit or AppKit.

The non-color catalog adapts the official
[KRDS design-token model](https://www.krds.go.kr/html/site/style/style_07.html)
to Taption: primitive values feed semantic product roles, which feed concrete
component tokens. Taption keeps its product identity and exact editor geometry;
this is a governance and ownership model, not a government-site visual skin.

## Public API

- Theme catalog schema, RGB values, validation, role/item lookup and numeric
  color calculations.
- `TaptionDesignTokenCatalog`, its typed semantic groups and its button,
  toggle, popup and Settings component tokens. The Settings contract owns
  shared text/button/slider/dropdown sizing plus primary-popup sizing and
  placement insets while the app resolves all colors from the active palette.
  Primitive values stay private to the
  package and are available only as reference IDs for audits.
- `PackagedSubtitleBoundaryHandleKind`,
  `PackagedSubtitleBoundaryArrowMetrics`,
  `PackagedSubtitleBoundaryHandleRGB`,
  `PackagedSubtitleBoundaryHandleColorPalette` and
  `PackagedSubtitleBoundaryHandleVisualState`, including copy-neutral semantic
  `PackagedSubtitleBoundaryHandleEmphasis`.
- `EditorThemePaletteCatalog.subtitleBoundaryHandleColors` for resolving every
  handle state from authored theme roles.
- `EditorThemeContrastPolicy` (UXD015H-A) holds the WCAG 2.2 leaf table.
  Text roles use their token size and weight; every current role is normal
  text at 4.5:1, and non-text graphics are 3:1. The policy also exposes
  `violations(in:)`, `correcting(_:)` (the smallest OKLCH lightness move that
  keeps hue, applied to foreground leaves only) and `minimumOpacity(...)`
  for adapter washes. Custom palettes keep the persisted payload unchanged.
  `contrastViolations(in:)` and `validateContrast(in:)` flag failures, and
  `contrastSafeResolvedDefinition(in:id:)` clamps the copy that is rendered.
  Bundled themes are corrected in place in the JSON behind their stable leaf
  IDs. Only the ordered theme-ID list is append-only.
  `ios/Scripts/audit_theme_contrast.py` exports the full rendered matrix.

The app adapter owns `Color`/`UIColor` conversion, persisted theme selection and
surface routing.

## Design-token levels

- `taption-design-tokens.json` is the canonical non-color source. Its
  primitive keys contain only raw number, opacity, duration and font-weight
  values and are never consumed by shipping views.
- Semantic tokens name typography, spacing, radius, elevation, opacity, size,
  motion, border and compact/regular responsive roles. App code consumes these
  only through `TaptionDesignTokens.semantic`.
- Component tokens use KRDS-style double-dash names and reference semantic
  tokens for shared button, toggle and popup contracts. App code consumes them
  only through `TaptionDesignTokens.components`.
- Existing color primitives, surface roles, state roles and contrast math stay
  in `editor-theme-palettes.json`; do not create a parallel color token source.
- Existing typography, spacing, radius, elevation, hit-target and shared-control
  values are preserved during adoption. Timeline, subtitle-frame and gesture
  geometry remain with their existing interaction owners and must not be moved
  into the visual token catalog.
