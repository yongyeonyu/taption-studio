# NLE C18 Layout Frame-X Cache Parity Checkpoint - 2026-06-26

## Summary

This checkpoint lets `TimelineViewportLayout.make` accept a precomputed
`TimelineFrameXCoordinateCache` without changing default behavior.

Matching caches can provide playhead content-X coordinates. Mismatched caches are
ignored so zoom/content-width/frame-count/display-scale drift cannot corrupt
timeline geometry.

## Change

- Added optional `frameXCache` parameters to `TimelineViewportLayout.make`.
- `TimelineViewportLayout` uses the cache only when its signature matches the
  layout content width, total frames, and display scale.
- Added parity tests for matching-cache and mismatched-cache paths.

## Proof Boundary

This checkpoint still does not retain or inject the cache from the live playback
render loop. It only proves the layout API can accept the cache without geometry
drift.
