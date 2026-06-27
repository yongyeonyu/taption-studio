# NLE C17 Frame-X Cache Store Checkpoint - 2026-06-26

## Summary

This checkpoint adds the retention layer needed before the frame-to-X cache can
be used in the live playback hot path.

Creating a precomputed frame-to-X map every display tick would be worse than the
old math. The cache must be reused while the active content-width, frame-count,
and display-scale signature is unchanged.

## Change

- Added `TimelineFrameXCoordinateCacheStore`.
- The store reuses the existing cache when the signature matches.
- The store rebuilds when content width, total frames, or display scale changes.
- The store supports explicit invalidation.

## Validation

- Focused viewport layout tests:
  `TimelineViewportLayoutTests`

## Proof Boundary

This checkpoint still does not wire the cache store into live playback. It
prevents the next hookup from rebuilding the frame-to-X map on every visual tick.
