# RELEASE v01.03.05

Release app version: `01.03.05`
Document version: `01.03.05-ios`
App build number: `337`

Status: `SEGMENT_BAND_FILL_CANDIDATE` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Scope

- fix(timeline): video-project subtitle segments invisible in the 8–60s zoom
  band — the boundary-arrow gate (absolute ≤60s visible) suppressed the
  aggregated fill while the editing gate (detail window, default 8s) left all
  per-block strokes/arrows/static text unmaterialized, so every block drew the
  near-transparent inactive fill. The aggregated-fill policy now stands down
  only when BOTH gates are open (`showsBoundaryArrows && allowsTimelineEditing`);
  subtitle-only projects were unaffected because short timelines collapse the
  editing threshold to fit-scale.
