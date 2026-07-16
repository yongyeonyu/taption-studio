# C1 follow-up — hardcoded `Color.cyan` accent sweep

The core C1 change makes the accent **themeable through the palette**
(`EditorChromePalette.accentPrimary` + derived fills/borders/strokes). Any view
that reads its accent from `editorInterfaceSettings.palette` now follows the
selected theme automatically.

**Gap:** ~125 sites across 19 views still hard-code `Color.cyan` (or the cyan hex
`#00C8FF`) directly instead of going through the palette. With the default **blue**
theme these read as roughly on-brand, but for the **orange / green / yellow**
themes they visibly clash. This is pre-existing debt (the views bypassed the
palette before C1), surfaced now that the accent is user-selectable.

## Affected views (grep `Color.cyan`)

TimelinePlayheadView, TimelineRulerView, SubtitleStylePanelView(+Text/+Background/
+Export/+Speaker), SubtitleEditorRowView, SubtitleTextSliceControlView,
TouchWidgetPopupViews, VideoTimelinePopupViews, VoiceInputPanelComponents,
EditorCanvasView+Popups, EditorSettingsPopupView, Pad/PadBottomMenuBarView,
Components/Help/HelpScreenView, SharedEditorHomeViews, SharedEditorBottomMenuViews,
SharedEditorPopupViews.

Most already hold `@Environment(\.editorInterfaceSettings)` (so `.palette.accentPrimary`
is in reach); a few pass `whiteModeEnabled`/palette down and would route the same way.

## Recommended approach (a focused, reviewable pass — NOT part of the core C1 commit)

1. Per site, classify the cyan: **themeable accent** (selection, active control,
   focus ring → `palette.accentPrimary` / `accentPrimaryFill` / `accentPrimaryStroke`)
   vs. **semantic** (a fixed indicator that should stay a specific color regardless
   of theme — leave it, but replace `Color.cyan` with an explicit named color so it
   reads as intentional).
2. Route the themeable ones through `palette`, matching the opacity tiers already in
   `EditorChromePalette` (`.accentPrimaryFill` 0.10, `.selectedSubtitleSegmentFill`
   0.22, `.accentPrimaryStroke`/`Border`, etc.).
3. Also theme `SubtitleEditorPanelLayoutMetrics.scrollbarThumbHex` (`#00C8FF`) —
   drive the scrollbar thumb from `palette.accentPrimary` where it's drawn.
4. Verify each theme on-device (Dex) — this is a visual pass; per-site judgement +
   screenshot review, not a blind find/replace.

Left out of the core C1 commit deliberately: it's a large (~125-site, 19-file),
regression-sensitive visual sweep that overlaps K1's consolidation and the
phase2/phase3 files, and each site needs the accent-vs-semantic judgement above.
Best done as its own branch/commit with Dex visual verification per theme.
