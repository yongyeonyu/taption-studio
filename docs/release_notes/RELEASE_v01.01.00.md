# RELEASE v01.01.00

Release date: 2026-07-11
Phase: IOS_EDITOR_RELEASE_V01_01_00
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.00.73`
Release app version: `01.01.00`
Document version: `01.01.00-ios`
App build number: `131`

## Summary

v01.01.00 is the owner-designated restore checkpoint (복귀지점) that packages
the KPD-091~093 owner-directed editor batches on top of v01.00.73. The git tag
`v01.01.00` on the release branch marks the exact tree to return to.

## Changes

- KPD-091: advanced settings opens as a standalone sheet (no settings card
  behind it), full EN/KO UI localization sweep for video-analysis and
  model-storage strings, and subtitle edges near a cut boundary auto-align to
  the boundary with magnet snap on cut boundaries.
- KPD-092: stronger two-finger slice detent, precision −10 is now the fastest
  scan (steeper negative-step interval curve + stride-2 fine sampling),
  "자막 자동 스냅" toggle in the cut-analysis tab, cut analysis runs in the
  background so subtitle editing stays available, the video-analysis menu
  turns blue while analysis runs, and a ruler triangle-pin help topic.
- KPD-093: clip length-adjust arrows are hidden behind the
  `AISS_NLE_CLIP_TRIM_HANDLES` dark flag (feature deferred, pipeline kept),
  VAD speech-region red dimming lightened to 20%, NLE clip boxes are now
  clearly visible (opaque strokes above the waveform, yellow 1.5pt border on
  the selected clip), the `<<` / `>>` transport buttons jump to the selected
  clip's first/last frame while in clip edit mode, and the Phone overflow-menu
  icon shows blue while video analysis runs.

## Validation

- KPD-093 self-review agent pass: 0 confirmed issues; source-inspection and
  unit expectations updated in the same commits.
- New unit coverage: `transportBoundaryJumpTargetsSelectedClipEdges`,
  `clipTrimHandlesAreHiddenByDefaultBehindDarkFlag`,
  `selectedClipBoxBorderIsYellowAndFullyOpaque`, plus the version
  checkpoint test updated to `01.01.00 (131)`.
- Device build/install and the focused suites for KPD-091~093 are requested
  from Dex in `docs/handoff/KPD_handoff.md` KPD-093/KPD-094; owner physical
  verification items remain tracked in the handoff ⚑ block.
- Known pre-existing (not from this release): unit test
  `renderSpinePathKeepsRequestedPlayheadMarkerOverlay` fails at HEAD due to a
  stale source-inspection expectation after the TimelineViewportCanvas
  refactor — flagged to Dex in KPD-093.
