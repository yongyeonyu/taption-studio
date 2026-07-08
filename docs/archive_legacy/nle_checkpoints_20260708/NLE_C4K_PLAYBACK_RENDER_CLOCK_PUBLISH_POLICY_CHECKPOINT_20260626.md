# NLE C4k Playback Render Clock Publish Policy Checkpoint

- date: `2026-06-26`
- branch: `main`
- lane: `C4. Render Surface / Static-Dynamic Split`
- base commit: `d72483c4`
- support agent: `Tesla` read-only playback-follow waveform/ruler recompute
  inspection
- goal: keep the 120Hz display-link visual path, but stop publishing
  interpolated timeline updates when the visual content cannot move by even a
  physical-pixel threshold.

## Change

- Added `TimelinePlaybackRenderClockPublishPolicy`.
- `TimelinePlaybackRenderClock` now accepts a minimum publish interval derived
  from viewport width, zoom scale, total frames, source FPS, and display scale.
- `TimelineViewportCanvas` reconfigures that threshold when viewport width,
  zoom, FPS, or total frames change.
- The display-link cadence still uses `PlaybackRefreshClock.supportedDisplayFPS`;
  this checkpoint does not lower iPad Pro 120Hz.

## Why

The local playback render clock still publishes `interpolatedTime` from
`CADisplayLink`, and each publish re-enters `TimelineViewportCanvas.body`. During
playback-follow that recomputes layout and calls the waveform/ruler content
closure. Previous checkpoints removed parent viewport binding churn, but the
local render surface still woke SwiftUI even when the playhead/viewport could
not move to a different physical pixel.

This checkpoint is a safe pre-tile-cache step: it preserves the device-max
display-link clock but coalesces no-visible-pixel-change publishes.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed.
- focused playback render clock/viewport/pixel-alignment tests passed:
  `ios/Reports/Logs/nle-c4k-playback-render-clock-publish-policy-tests.log`
- generic iOS build passed:
  `ios/Reports/Logs/nle-c4k-generic-ios-build.log`

## Remaining Proof

- This does not fully isolate waveform/ruler static render data from the
  playback-follow layout stream.
- The next C4 checkpoint should add explicit render signatures or cache seams
  for ruler ticks and waveform columns/speech bands.
- Fresh physical iPad CPU, jitter, and screenshot proof is still required.
