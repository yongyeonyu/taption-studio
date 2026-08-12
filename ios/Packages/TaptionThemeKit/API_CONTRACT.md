# TaptionThemeKit API contract

`TaptionThemeKit` is the UI-free source package for authored editor-theme data
and deterministic visual-state calculations. It may use Foundation value types
only and must not import SwiftUI, UIKit or AppKit.

## Public API

- Theme catalog schema, RGB values, validation, role/item lookup and numeric
  color calculations.
- `PackagedSubtitleBoundaryHandleKind`,
  `PackagedSubtitleBoundaryArrowMetrics`,
  `PackagedSubtitleBoundaryHandleRGB`,
  `PackagedSubtitleBoundaryHandleColorPalette` and
  `PackagedSubtitleBoundaryHandleVisualState`, including copy-neutral semantic
  `PackagedSubtitleBoundaryHandleEmphasis`.
- `EditorThemePaletteCatalog.subtitleBoundaryHandleColors` for resolving every
  handle state from authored theme roles.

The app adapter owns `Color`/`UIColor` conversion, persisted theme selection and
surface routing.
