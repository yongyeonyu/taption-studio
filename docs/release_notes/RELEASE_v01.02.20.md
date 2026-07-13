# RELEASE v01.02.20

Release app version: `01.02.20`
Document version: `01.02.20-ios`
App build number: `252`

## Changes

- Fixes the missing STT2 Turbo controls on normal iPhone and iPad TestFlight
  installs by using the internal distribution channel instead of hidden Admin
  Mode for STT2 visibility and actions.
- Keeps unrelated Admin Mode, payment and premium surfaces on their existing
  gates.
- Keeps public App Store builds fail-closed for STT2. iPhone remains
  selective-only; eligible high-tier iPad full comparison remains power,
  thermal and memory gated.

## Validation

- `git diff --check`: PASS.
- iPhone internal-channel/Admin-off plus public fail-closed focused regression:
  `6/6 PASS`, failures `0`, skipped `0`;
  `ios/Reports/Logs/stt2-testflight-visibility-iphone-tests.log`.
- Generic iOS build: PASS;
  `ios/Reports/Logs/stt2-testflight-visibility-generic-build.log`.
- Version validation and active release snapshot audit: PASS; audit unit tests
  `7/7 PASS`.
- Local fixture validation: PASS.
- Version plus iPhone STT2/TestFlight visibility focused tests: `7/7 PASS`,
  failures `0`, skipped `0`;
  `ios/Reports/XCResult/testflight-01.02.20-252-focused.xcresult`.
- Generic Release iOS build: PASS;
  `ios/Reports/Logs/testflight-generic-release-build-01.02.20-252.log`.
- Archive: PASS,
  `ios/Reports/Archives/Taption-01.02.20-252.xcarchive`.
- Export: PASS,
  `ios/Reports/TestFlightExport/01.02.20-252/Taption.ipa`.
- IPA metadata: `01.02.20 (252)`, iPhone+iPad family `[1,2]`, Apple
  Distribution signed; SHA-256
  `5f218e4e6e59a3ad5438b2a25a966be47cdb9a149f08a1197b3b251f9c3f5a29`.
- Upload: PASS, delivery UUID
  `e7522fdc-865f-4b76-945b-6f38b6a7a814`,
  `ios/Reports/Logs/testflight-upload-01.02.20-252.log`.
- App Store Connect: `VALID` / `INTERNAL_ONLY`, errors `0`.

## Proof boundary

- TestFlight distribution will prove packaging and availability for download,
  not real Turbo model preparation or recognition behavior. Same-media iPhone
  and high-tier iPad recognition/latency/thermal proof remains open.
