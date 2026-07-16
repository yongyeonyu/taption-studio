# K1 — Settings / Popup sizing audit → design tokens

**Status:** audit complete (read-only). **Full replacement is HELD until phase2 (B2 settings)
and phase3 (button sizes) land** — those lanes edit the same settings/button files and would
collide with a mass token substitution. This doc makes the eventual replacement mechanical.

Scope: the settings popup + shared popup surfaces (17 files) —
`UI/Release/SettingsRelease/*` (8), `UI/Common/SharedEditorPopupViews.swift`,
`SharedEditorBottomMenuViews.swift`, `SubtitleVideoExportProgressPopupView.swift`,
`UI/Release/{EditorCanvasView+Popups, PremiumFeaturePopupView, TimelineMarkerMemoPopupView,
TouchWidgetPopupViews, VideoTimelinePopupViews, WaveformVADRunPopupView}.swift`.

## Existing token infrastructure (partially adopted)

- `TaptionControlMetrics` (UI/Common): `popupTitleFontSize 16`, `textButtonFontSize 14`,
  `textButtonVisibleHeight 36`, `minimumTouchTargetHeight 44`, `textButtonHorizontalPadding 16`.
  Already referenced (e.g. `textButtonVisibleHeight` ×10, `textButtonFontSize` ×7) — but many
  peer sites still hard-code the same or drifting values.
- `EditorTextScaleMetrics` (UX/Common): editor/timeline base font sizes (16/15/14/12) — Dynamic-Type
  scaled; **out of K1 scope** (K1 = fixed chrome sizing, not the scalable content text).
- `EditorSettingsPopupView.Metrics` (local enum): panelPadding 5, titleFontSize 12,
  detailButtonSize 16, stepButtonWidth 32, stepButtonHeight 24, valueBadgeHeight 24,
  footerButtonHeight 29, popup width/height, categoryTab sizing.

The gap: ~230 inline literal sites duplicate/drift from these, and the per-view local `Metrics`
enum is invisible to peer popups. K1 promotes the **de-facto majority values** to a shared token
set and replaces the literals — **keeping the existing look** (naming the tiers, not collapsing them).

## Audit — FONT SIZE distribution (`.system(size:)`, 17 files)

| pt | count | weights | de-facto role | → proposed token |
|---:|---:|---|---|---|
| 12 | 38 | bold 25 / medium 8 / semibold 5 | control label / caption (dominant) | `controlFontSize` |
| 13 | 26 | bold 22 / medium 2 / black 1 | row label & value | `rowLabelFontSize` |
| 11 | 21 | medium 12 / bold 6 / semibold 3 | small caption / hint | `captionFontSize` |
| 14 | 15 | bold 12 / regular 2 / semibold 1 | primary control | = `textButtonFontSize` (exists) |
| 18 | 11 | bold 10 / heavy 1 | section / group title | `sectionTitleFontSize` |
| 16 | 11 | bold 8 / semibold 3 | popup title | = `popupTitleFontSize` (exists) |
| 10 | 11 | medium 6 / semibold 5 | micro badge / mono value | `microFontSize` |
| 15 | 8 | bold 8 | secondary header | `subtitleFontSize` |
| 22 | 4 | semibold 3 / bold 1 | large popup header | `titleLargeFontSize` |
| 23,17,9,8,24,20 | 1–2 each | — | one-off drift → snap to nearest tier |

## Audit — CONTROL HEIGHT distribution (`.frame(height:)` + tokens)

| pt | source | de-facto role | → proposed token |
|---:|---|---|---|
| 40 | 9× inline (SharedEditorPopupViews) | popup action button | `popupActionButtonHeight` |
| 36 | token ×10 | standard text button | = `textButtonVisibleHeight` (exists) |
| 32 | 7× inline (SettingsRelease) + `stepButtonWidth` | compact settings control | `compactControlHeight` |
| 38, 34 | 2× each | 36 drift | snap → `textButtonVisibleHeight` |
| 29 | `footerButtonHeight` | footer button | promote to shared `footerButtonHeight` |
| 24 | `stepButtonHeight`, `valueBadgeHeight` | stepper / value badge | `stepperControlHeight` |
| 44 | token ×3 | min touch target | = `minimumTouchTargetHeight` (exists) |

**Three competing "button heights" today: 40 (popup) / 36 (token) / 32 (settings).** K1 names each
tier so they stay intentional instead of accidental.

## Audit — HORIZONTAL PADDING distribution

| pt | count | role | → proposed token |
|---:|---:|---|---|
| 10 | 10 | compact control inset | `controlHPaddingTight` |
| 16 | 6 | standard button inset | = `textButtonHorizontalPadding` (exists) |
| 20 | 6 | panel content inset | `panelContentHPadding` |
| 8 | 5 | tight inset | `controlHPaddingMicro` |
| 24,18,28,14 | 3–4 each | container / one-off | snap to nearest tier |

## Proposed token module (additive — extend the existing family)

Promote to `TaptionControlMetrics` (or a sibling `SettingsPopupMetrics` in UI/Common that the local
`EditorSettingsPopupView.Metrics` then re-exports, so no call-site churn there). Every value below is
an **existing** de-facto number — the feel is unchanged:

```
// Type scale (fixed chrome; distinct from EditorTextScaleMetrics content text)
titleLargeFontSize   = 22
sectionTitleFontSize = 18
popupTitleFontSize   = 16   // exists
subtitleFontSize     = 15
textButtonFontSize   = 14   // exists (primary control)
rowLabelFontSize     = 13
controlFontSize      = 12   // dominant
captionFontSize      = 11
microFontSize        = 10

// Control-height scale
popupActionButtonHeight = 40
textButtonVisibleHeight = 36   // exists
compactControlHeight    = 32
footerButtonHeight      = 29
stepperControlHeight    = 24
minimumTouchTargetHeight = 44  // exists

// Horizontal padding scale
controlHPaddingMicro = 8
controlHPaddingTight = 10
textButtonHorizontalPadding = 16  // exists
panelContentHPadding = 20
```

## Replacement plan (execute AFTER phase2/3 land)

1. Add the token module (above) — additive, no behavior change.
2. Rebase phase6 onto the post-phase2/3 `main`; re-run this audit to catch any new literals those
   lanes introduced.
3. Mechanically replace the ~230 literal sites with their tier token (snap the handful of drift
   values 38/34→36, 23→22, 17→18, etc. — a deliberate, feel-preserving normalization; call each out).
4. Point `EditorSettingsPopupView.Metrics` at the shared tokens so the local enum stops being a
   private fork.
5. Add a Swift Testing guard asserting the token scale values (regression fence on the tiers).

Snapping drift values is the only visible change; every dominant value is preserved exactly.
