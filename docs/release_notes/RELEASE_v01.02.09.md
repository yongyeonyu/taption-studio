# RELEASE v01.02.09

Release app version: `01.02.09`
Document version: `01.02.09-ios`
App build number: `241`

## Changes

- Decodes VP8/VP9 video and Opus audio through one libVLC playback clock before
  Apple HEVC/AAC muxing, preventing the audio-only decoder from ending early.
- Waits for both the expected video frames and decoded audio samples before an
  explicit decoder stop.

## Validation

- Generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-combined-clock-pre241.log`).
- Connected-iPad VP8 transcode: FAIL. The output remained HEVC/AAC at 640x360
  but duration was still 4.5 seconds versus the 5.008-second source
  (`ios/Reports/BetaDeviceTest/codec-transcode-vp8-241/`).
