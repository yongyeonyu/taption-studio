# NLE C19 Frame-X Cache Live Hookup Checkpoint - 2026-06-26

## Summary

This checkpoint wires the frame-to-X cache seam into `TimelineViewportCanvas`
layout creation.

`TimelineViewportCanvas` now retains a non-publishing cache owner and passes a
matching `TimelineFrameXCoordinateCache` into `TimelineViewportLayout.make`.

## Change

- Added `TimelineFrameXCoordinateCacheOwner`.
- Added a `@StateObject` cache owner to `TimelineViewportCanvas`.
- The owner resolves and reuses the frame-to-X cache by content-width,
  total-frame, and display-scale signature.
- `TimelineViewportLayout.make` receives that cache and falls back to existing
  math if the signature ever mismatches.

## Validation

- Focused viewport layout tests:
  `TimelineViewportLayoutTests`
- Generic iOS build:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## Proof Boundary

This is the first live hookup, but it is still not real-device performance proof.
The next connected-iPad log must prove cache rebuilds are not happening per
playback tick and that 120Hz visual cadence, CPU, blur/jitter, and keyboard/focus
behavior are acceptable.
