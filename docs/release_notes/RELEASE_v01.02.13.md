# RELEASE v01.02.13

Release app version: `01.02.13`
Document version: `01.02.13-ios`
App build number: `245`

## Changes

- Adds a focused connected-device cancellation gate for VP8/VP9 conversion.
- The gate cancels an active conversion and fails if any temporary video,
  decoded-audio or final-output artifact remains.

## Validation

- Generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-cancel-cleanup-generic-pre245.log`).
- Connected-iPad VP8 cancellation cleanup: PASS; cancellation observed and
  temporary leftover count `0`
  (`ios/Reports/BetaDeviceTest/codec-transcode-cancel-vp8-245/`).
- Focused Test Console plan/autorun tests: `47/47 PASS`
  (`ios/Reports/Logs/webm-cancel-focused.xcresult`).
- Added a fail-closed oldest-iPad Instruments A/B harness and trace analyzer.
  Current iPad rehearsal completed but rejected the render-spine candidate; it
  is not oldest-device completion proof.
