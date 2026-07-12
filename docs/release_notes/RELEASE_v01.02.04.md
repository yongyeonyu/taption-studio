# RELEASE v01.02.04

Release app version: `01.02.04`
Document version: `01.02.04-ios`
App build number: `236`

## Changes

- Added a SwiftVLC/libVLC media inspector that identifies AV1, VP8, VP9,
  HEVC and H.264 FourCC values in either byte order and reports duration,
  video geometry and audio-track metadata.
- Registered VP8 and VP9 in the existing source-codec → HEVC route model with
  an honest `planned` support state until audio-preserving `_enc` transcoding is
  implemented and verified.
- Added the internal `codec_inspection` device plan and an explicit expected
  codec launch contract for real VP8/VP9 WebM fixtures.
- Kept the existing SwiftVLC/libVLC dependency; no retired FFmpegKit or new
  codec binary was added.

## Validation

- Pre-install generic iOS Debug build: PASS
  (`ios/Reports/Logs/codec-inspection-generic-debug-pre236.log`).
- Connected-iPad VP8 inspection: `3/3 PASS`; `VP80`, `640x360`, `60.0024fps`,
  `5.008s`, Opus stereo `48kHz`.
- Connected-iPad VP9 inspection: `3/3 PASS`; `VP90`, `640x360`, `60.0024fps`,
  `5.008s`, Opus stereo `48kHz`.
- Focused connected-iPad codec/console tests: `49/49 PASS`
  (`ios/Reports/XCResult/codec-inspection-focused-236.xcresult`).
- Debug/Release generic iOS builds: PASS
  (`ios/Reports/Logs/codec-inspection-generic-debug-236.log`,
  `ios/Reports/Logs/codec-inspection-generic-release-236.log`).
- Existing AV1 software-codec release audit: PASS after archived evidence refs
  were corrected; VP8/VP9 remain outside that approval.
- Installed metadata `01.02.04 (236)` and final normal-app launch: PASS.
- Evidence:
  `docs/validation_evidence/optimize_vp8_vp9_inspection_20260713.md`.
