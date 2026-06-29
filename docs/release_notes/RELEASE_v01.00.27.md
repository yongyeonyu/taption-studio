# RELEASE v01.00.27

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_27
Base branch: `main`
Immediately previous release: `v01.00.26`
Release app version: `01.00.27`
Document version: `01.00.27-ios`
App build number: `83`

## Summary

v01.00.27 is the C114 dense subtitle track primitive reducer checkpoint. It
keeps the v01.00.15 playhead/time-widget UI contract and reduces duplicated
dense playback body/chrome primitives only when localized playback rendering is
active and visible subtitle text/editing bodies are not needed.

## Highlights

- Adds a dense primitive reducer for subtitle track per-block body and chrome
  overlays during pure dense playback.
- Preserves active, selected, editing, overlap, boundary-adjusted, long-press,
  selection, drag, and merge-preview subtitle blocks.
- Adds compact C114 render-packet diagnostics and analyzer gates for reducer
  active state, skipped interactive/chrome primitives, reduced static primitive
  count, pressure reduction, owner candidate, and violation count.
- Wires changed-feature and dense NLE validation runners to require C114 proof.
- Keeps user-visible copy unchanged.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- Focused simulator XCTest for version, C114 render-packet diagnostics, and
  reducer policy.
- Generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c114-dense-primitive-v83 build -quiet`
- Connected-iPad install/launch on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c114-dense-primitive-pass-20260629T0010Z/`
  passed `basic_features` and dense snap-on `nle_playback`.
- Connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c114-dense-primitive-snap-off-20260629T0015Z/`.
- NLE analyzer highlights:
  failures `[]`, app version/build `01.00.27 (83)`, display `120.0`,
  source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`, render
  packet samples `16/16`, SwiftUI publish events `0`, C114 boundary primitive
  reducer ratio `1.0`, interactive/chrome primitive reduction max `95/95`,
  reduced static primitive max `98`, static primitive pressure reduction max
  `190`, reduced static pressure score max `1.02`, violation sum `0`, CPU p95
  `48.5` snap-on / `48.5` snap-off, and visual snapshots captured.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not part of this C114 slice unless speech/voice-input
  or release-wide surfaces change.
