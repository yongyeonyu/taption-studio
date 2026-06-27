# NLE C4i Dynamic Fill Overlay Alignment Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- goal: keep selected/active/editing subtitle fill overlays on the same pixel
  grid as the static segment fill.

## Change

- `SegmentTimelineDynamicFillOverlayPolicy` now exposes
  `pixelAlignedOverlayRect(...)`.
- `SubtitleFrameTrackView` uses the aligned overlay rect for dynamic selected,
  active, and editing fill placement.
- Dynamic fill overlay frame and position now use aligned rect width, height,
  midX, and midY instead of raw fractional segment geometry.

## Why

C4h aligned the static segment fill, but selected/active/editing fill is drawn as
a dynamic overlay above that static canvas. If the overlay kept raw fractional
geometry, selected segments could still look soft even after the static fill
fix. This checkpoint keeps both static and dynamic fill surfaces on the same
display pixel grid.

## Validation

- `git diff --check` passed.
- focused dynamic fill/static surface/playhead tests passed:
  `ios/Reports/Logs/nle-c4i-dynamic-fill-overlay-alignment-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4i-generic-ios-build.log`

