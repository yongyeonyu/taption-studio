# NLE C4d Static/Dynamic Selection Surface Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- goal: keep playback active/selected subtitle changes out of the static subtitle
  surface rebuild path while preserving the 01.00.15 visible timeline contract.

## Change

- `SegmentTimelineStaticRenderSignature` now treats geometry, merge-preview fill,
  and palette as static-surface inputs.
- `activeSubtitleID`, `selectedSubtitleID`, and `editingSubtitleID` remain exposed
  in diagnostics, but no longer participate in static-surface equality or rebuild
  reason selection.
- `SubtitleSegmentTrackCanvasLayer` draws the stable base fill only.
- `SegmentTimelineDynamicFillOverlayView` owns selected/active/editing fill above
  the static canvas and below text, playhead tail, stroke, arrows, diamonds, and
  snap guides.

## Why

Playback text-focus work intentionally lets the visual active subtitle follow
playback boundaries. Before this checkpoint, that visual selection could mark
the subtitle canvas as `.selection` dirty and rebuild the static fill surface at
boundary crossings. That directly violated the NLE split: static subtitle boxes
should not be repainted just because the dynamic playhead/active subtitle state
moved.

## Validation

- `git diff --check` passed.
- focused static/dynamic render surface tests passed:
  `ios/Reports/Logs/nle-c4d-static-dynamic-selection-surface-tests.log`
- adjacent playback/render tests passed:
  `ios/Reports/Logs/nle-c4d-render-surface-adjacent-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4d-generic-ios-build.log`

## Agent Review

- Euclid read-only explorer independently identified the same remaining seam:
  playback boundary crossing mutates visual active/selected subtitle state while
  the static render signature included those IDs.
- Recommendation adopted: make this checkpoint a subtitle-track render-surface
  split only; do not touch gestures, text editing, waveform, Metal, or
  `drawingGroup` defaults.

