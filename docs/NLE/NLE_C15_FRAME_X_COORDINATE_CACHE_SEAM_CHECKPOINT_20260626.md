# NLE C15 Frame-X Coordinate Cache Seam Checkpoint - 2026-06-26

## Summary

This checkpoint introduces the first explicit frame-to-X coordinate cache seam
for the NLE playback hot path.

The new seam precomputes `frame -> contentX` values for the active timeline
content width, frame count, and display scale. Playback can later use this as an
O(1) lookup source instead of recomputing coordinate ratios on every visual tick.

## Change

- Added `TimelineFrameXCoordinateCache` beside `TimelineViewportFrameGeometry`.
- Added focused `TimelineViewportLayoutTests` coverage for:
  - all frame coordinates are precomputed;
  - lookup clamps out-of-range frames;
  - cached values match existing `TimelineViewportFrameGeometry`;
  - signature changes detect zoom/content-width, frame-count, and display-scale
    changes.

## Proof Boundary

This checkpoint creates and tests the seam only. It does not yet wire the cache
into the live `TimelineViewportCanvas` playback render loop, so it does not claim
runtime CPU improvement by itself.
