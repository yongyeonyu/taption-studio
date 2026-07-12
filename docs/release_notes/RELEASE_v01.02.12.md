# RELEASE v01.02.12

Release app version: `01.02.12`
Document version: `01.02.12-ios`
App build number: `244`

## Changes

- Adds `.webm` to the document picker and detects VP8/VP9 before editor open.
- Reuses the compatibility confirmation surface for AV1, VP8 and VP9, runs the
  verified HEVC/AAC conversion, stores its managed `_enc` cache and opens that
  cached result in the editor.
- Promotes VP8/VP9 codec routes from planned to implemented.

## Validation

- Focused route/import tests: `13/13 PASS`
  (`ios/Reports/Logs/webm-public-import-focused-tests.log`; xcresult summary).
- Generic iOS Debug/Release builds: PASS
  (`ios/Reports/Logs/webm-public-import-generic-debug.log`,
  `ios/Reports/Logs/webm-public-import-generic-release.log`).
- Connected-iPad install/launch and implemented VP8 route regression: PASS
  (`ios/Reports/Logs/device-build-244.log`,
  `ios/Reports/BetaDeviceTest/codec-transcode-vp8-244/`).
