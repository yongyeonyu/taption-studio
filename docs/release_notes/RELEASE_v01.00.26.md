# RELEASE v01.00.26

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_26
Base branch: `main`
Immediately previous release: `v01.00.25`
Release app version: `01.00.26`
Document version: `01.00.26-ios`
App build number: `82`

## Summary

v01.00.26 is the C113 NLE visible-density primitive-pressure owner-selection
checkpoint. It keeps the v01.00.15 playhead/time-widget UI contract restored,
adds compact primitive-pressure diagnostics to timeline render packets, and
requires C113 evidence in dense `nle_playback` device validation.

## Highlights

- Adds C113 timeline render-packet fields for visible density, static segment
  primitives, chrome overlay primitives, dynamic overlay primitives, retained
  geometry state, primitive-pressure score, violation count, and owner candidate.
- Extends the device timeline analyzer with fail-closed C113 evidence gates.
- Wires changed-feature and dense NLE validation runners to require C113 proof.
- Keeps user-visible copy unchanged.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- Focused simulator XCTest for version, timeline render-packet C113 fields, and
  timeline ruler cache/tick policy.
- Generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected-iPad install/launch on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c113-primitive-pressure-pass-20260628T230416Z/`
  passed `basic_features` and dense snap-on `nle_playback`.
- Connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c113-primitive-pressure-snap-off-20260628T230716Z/`.
- NLE analyzer highlights:
  failures `[]`, app version/build `01.00.26 (82)`, display `120.0`,
  source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`, render
  packet samples `17/16`, SwiftUI publish events `0`, C113 boundary primitive
  pressure ratio `1.0`, visible density max `96`, static primitive max `288`,
  dynamic primitive max `5`, pressure score max `3.05`, violation sum `0`, CPU
  p95 `77.3` snap-on / `80.5` snap-off, and visual snapshots captured.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not part of this C113 slice unless speech/voice-input
  or release-wide surfaces change.
- Post-checkpoint playhead placement proof
  `ios/Reports/BetaDeviceTest/playhead-placement-raw-proof-20260629T0830Z/`
  kept app version/build `01.00.26 (82)` and passed connected-iPad
  `basic_features` plus dense `nle_playback` with handle/grip line desync max
  `0.0`, handle rail violations `0`, idle grip detach count `0`, time widget
  applied width min `92.0`, and subtitle preview applied width min `220.0`.
