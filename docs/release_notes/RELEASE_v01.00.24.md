# RELEASE v01.00.24

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_24
Base branch: `main`
Immediately previous release: `v01.00.23`
Release app version: `01.00.24`
Document version: `01.00.24-ios`
App build number: `80`

## Summary

v01.00.24 is the C111 NLE snap-on CPU root-cause reducer checkpoint. It keeps
C110 localized boundary transactions, removes the remaining active-subtitle
root publish path from ordinary playback boundary crossings, and moves localized
playback bus subscribers into smaller overlay wrapper views.

## Highlights

- Makes playback visual active-subtitle state non-published so boundary
  crossings do not wake the root editor model.
- Keeps subtitle, playhead, and video overlay boundary updates on the localized
  visual transaction bus.
- Moves localized bus state out of large viewport/video/playhead parents and
  into narrow overlay child views.
- Adds C111 analyzer evidence for root publish suppression, localized playback
  bus count, snap state, and boundary-near tick budget.
- Extends changed-feature and NLE matrix routing so C111 proof is required for
  NLE playback validation.

## Validation

- `git diff --check` passed.
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
  passed.
- `cd ios && Scripts/validate_version.sh` passed.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Connected iPad `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E` build/install/launch
  passed with logs under `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Changed-feature iPad proof passed:
  `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-pass-20260628T181547Z/`
  covered `basic_features`, `editor_workflow`, and dense snap-on
  `nle_playback`.
- Dense snap-off iPad proof passed:
  `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-snap-off-20260628T181710Z/`.
- C111 NLE analyzer evidence:
  - failures `[]`
  - display `120.0`, source/observer `30.0`, frame drops `0`
  - playback cache rebuilds `0`, render packet samples `16/17`
  - SwiftUI publish events `0`
  - C111 root active-subtitle publish max `0`
  - C111 suppressed root publish max `1`
  - C111 localized playback bus max `1`
  - snap tick budget max below `0.007ms`
  - CPU p95 `81.8` snap-on / `79.1` snap-off

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not part of this C111 slice unless speech/voice-input
  or release-wide surfaces change.
