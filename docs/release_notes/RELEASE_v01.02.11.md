# RELEASE v01.02.11

Release app version: `01.02.11`
Document version: `01.02.11-ios`
App build number: `243`

## Changes

- Preserves every decoded HEVC frame and scales its mux time range to the
  source WebM duration when container-reported FPS produces a shorter track.
- Keeps the complete decoded Opus audio range without truncating both tracks to
  the shorter intermediate duration.

## Validation

- Generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-duration-normalization-pre243.log`).
- Connected-iPad VP8 and VP9 transcode: PASS
  (`ios/Reports/BetaDeviceTest/codec-transcode-vp8-243/`,
  `ios/Reports/BetaDeviceTest/codec-transcode-vp9-243/`). Both outputs preserve
  HEVC/AAC, 640x360, 5.008 seconds, full Opus samples, managed-cache reuse and
  playback advancement.
