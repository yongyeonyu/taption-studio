# NLE C4e Playhead Invalidation And Pixel Alignment Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- goal: reduce playback-driven SwiftUI invalidation and subpixel jitter without
  lowering device-max visual cadence or changing the v01.00.15 UI/UX contract.

## Change

- `ContentViewModel.syncPlaybackState(currentTime:)` now clears
  `isPlayheadSnapped` only when it is actually true.
- Playback ticks that are already unsnapped continue through the existing
  `silentVideoState + playTimePublisher` lane without an unnecessary
  `@Published isPlayheadSnapped` wake-up.
- `TimelineViewportLayout` accepts an optional `displayScale` and pixel-aligns
  playback-follow content offset and playhead screen X when that scale is
  provided by the real view environment.
- `TimelineViewportState.followPlayheadCentered` accepts the same optional
  display scale so persisted playback-follow offset stays on the drawable pixel
  grid.

## Why

The 120Hz visual path must stay active on iPad Pro. The fix is not to reduce
display cadence; it is to remove unnecessary model publishes and keep dynamic
playhead/viewport primitives aligned to the device pixel grid. This targets two
observed regressions:

- SwiftUI-wide invalidation from unchanged playback snap state.
- blur/jitter risk from fractional playback-follow offsets while the timeline
  surface is moving.

## Validation

- `git diff --check` passed.
- focused playhead invalidation and viewport pixel-alignment tests passed:
  `ios/Reports/Logs/nle-c4e-playhead-invalidation-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4e-generic-ios-build.log`

## Agent Review

- Raman read-only explorer identified the `isPlayheadSnapped = false` per-tick
  publish as the smallest model invalidation seam and confirmed that
  `silentVideoState + playTimePublisher` is the intended playback tick lane.
- Raman recommended leaving `PlaybackRefreshClock` and display FPS untouched;
  this checkpoint follows that recommendation.

