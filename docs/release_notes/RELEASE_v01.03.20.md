# RELEASE v01.03.20

Release app version: `01.03.20`
Document version: `01.03.20-ios`
App build number: `352`

Status: `LOW_ZOOM_SUBTITLE_TEXT` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope (owner perf batch — part 2: subtitle-segment text at lower zoom)

- feat(timeline): subtitle-segment TEXT now stays visible at a wider (lower-zoom)
  window than interactive editing. Previously the 8s edit "detail window" gated
  BOTH text and edit-bodies, so text vanished when zoomed out. Now the cached,
  non-interactive static text raster is materialized across a `2.0x` wider overview
  window (`SubtitleTimelineSegmentMaterializationPolicy.textOverviewWindowMultiplier`,
  `materializesText`), while interactive edit-bodies stay gated on
  `allowsTimelineEditing` — so text shows at lower zoom WITHOUT re-adding the
  low-zoom interaction jank. Text renders from the static source window
  (`cachedTextLayoutPassResolution` keys on `sourceWindow`, not the emptied
  interactive block layouts).

NEEDS Dex device verification: tune `textOverviewWindowMultiplier` for legibility
vs. cost, and confirm no low-zoom jank regression. (Raster still uses `.byClipping`;
a truncate/ellipsize legibility pass is a follow-up.)
