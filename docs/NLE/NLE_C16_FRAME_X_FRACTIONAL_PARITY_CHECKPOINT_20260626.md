# NLE C16 Frame-X Fractional Parity Checkpoint - 2026-06-26

## Summary

This checkpoint refines the frame-to-X cache seam before wiring it into live
playback.

The cache now keeps content-space coordinates unquantized and supports
fractional render-frame lookup. Pixel alignment remains a screen-space concern.

## Change

- `TimelineFrameXCoordinateCache` stores raw content-space coordinates.
- Added `contentX(forFrame: Double)` and `screenX(forFrame: Double, ...)`.
- Added tests proving:
  - display scale does not quantize content-space coordinates;
  - fractional render-frame coordinates match existing `TimelineViewportLayout`
    smooth playback geometry;
  - screen-space lookup still aligns to display pixels.

## Proof Boundary

This is still a seam/parity checkpoint. It prepares the cache for the 120Hz
visual path, but does not yet replace live timeline coordinate calculation.
