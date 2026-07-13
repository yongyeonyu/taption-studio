# RELEASE v01.02.17

Release app version: `01.02.17`
Document version: `01.02.17-ios`
App build number: `249`

## Changes

- Publishes the iPhone+iPad shared Release target to TestFlight.
- Includes the iPhone three-row subtitle editor, Canvas-left hamburger menu,
  persistent video close X, and isolated main-playback lane with no overlap
  against the global canvas, zoom toolbar or touchpad.
- Includes the canonical `<VideoName>.fcpxml` plus sibling
  `<VideoName>.assets/` project contract, actual confirmed-cut clip splits,
  embedded subtitle titles and fail-closed asset hashes.
- Pins LoRA Policy `1.0.0` to final source SHA-256
  `c32ba64257a9dc46c8b46e49c7a4843084872f533aa970eb809dd4e62eb68897`.

## Validation

- `git diff --check`: PASS.
- `Scripts/validate_version.sh`: `Version OK: 01.02.17`.
- Generic Release iOS build: PASS,
  `ios/Reports/Logs/testflight-generic-release-build-01.02.17-249.log`.
- archive: PASS,
  `ios/Reports/Archives/Taption-01.02.17-249.xcarchive`.
- export: PASS,
  `ios/Reports/TestFlightExport/01.02.17-249/Taption.ipa`.
- IPA: Apple Distribution signed, iPhone+iPad family `[1,2]`, SHA-256
  `49613550380ff668d0961554a0514f411c6a02fa8c8cd0e91e8f8a3763e77259`.
- upload: PASS, delivery UUID `47843da0-8727-4c3a-9bb0-428b4bc1ed3f`,
  `ios/Reports/Logs/testflight-upload-01.02.17-249.log`.
- App Store Connect: `VALID` / `INTERNAL_ONLY`, errors `0`.

## Proof boundary

- TestFlight upload and processing prove distribution readiness only. Physical
  iPhone/iPad install, Help/Auto Caption and live project round-trip behavior
  remain separate proof gates.
