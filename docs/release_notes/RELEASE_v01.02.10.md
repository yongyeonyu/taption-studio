# RELEASE v01.02.10

Release app version: `01.02.10`
Document version: `01.02.10-ios`
App build number: `242`

## Changes

- Moves HEVC frame appends off the libVLC display callback with a bounded
  eight-frame queue so audio delivery is not starved by video encoding.
- Records decoded video duration, decoded audio duration and actual/expected
  audio sample counts before muxing.

## Validation

- Generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-decoupled-video-pre242.log`).
- Connected-iPad VP8 transcode: FAIL. Intermediate telemetry proved audio was
  complete (`240384/240384` samples, 5.008 seconds) while the HEVC video track
  was 4.5 seconds (`ios/Reports/BetaDeviceTest/codec-transcode-vp8-242/`).
