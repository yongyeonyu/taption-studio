# RELEASE v01.02.05

Release app version: `01.02.05`
Document version: `01.02.05-ios`
App build number: `237`

## Changes

- Added concurrent libVLC video and Opus-audio decoding for VP8/VP9 WebM media.
- Video frames feed the existing Apple HEVC writer while decoded audio is
  preserved as PCM and muxed into a compatible HEVC MOV.
- Added a real-device `codec_transcode` plan that verifies output codec,
  duration, audio metadata/playback, managed `_enc` reuse and output artifacts.

## Validation

- Pre-install generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-generic-debug-pre237.log`).
- Focused tests, Release build and connected-iPad VP8/VP9 execution: pending.
