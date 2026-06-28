# RELEASE v01.00.21

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_21
Base branch: `main`
Immediately previous release: `v01.00.20`
Release app version: `01.00.21`
Document version: `01.00.21-ios`
App build number: `77`

## Summary

v01.00.21 is the C108 NLE boundary transaction proof checkpoint. It keeps the
public product surface unchanged while adding boundary-adjacent evidence that
can fail a no-video-drop run when UI/update budget proof is missing or over
budget.

## Highlights

- Adds C108 boundary transaction identity and frame context to playback active
  subtitle sync logs.
- Anchors SwiftUI playback publish budget samples to the current frame.
- Adds analyzer gates that correlate boundary crossings with active sync,
  playhead widget placement, render packets, CPU, tick budget, publish budget,
  and frame-drop counter evidence.
- Extends changed-feature and NLE matrix routing so boundary/playback sync
  owners require C108 NLE proof.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- `cd ios && Scripts/validate_version.sh`
- Generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected-iPad focused XCTest:
  `Test-Taption-2026.06.29_01-28-25-+0900.xcresult`, passed `3`, failed `0`.
- Connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c108-boundary-transaction-pass-20260629T0136Z/`
  with `basic_features` and dense snap-on `nle_playback` passed.
- Connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c108-boundary-transaction-snap-off-20260629T0139Z/`
  passed.
- Both current-code NLE runs recorded failures `[]`, display `120.0`,
  source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`, render
  packet samples `17`, SwiftUI publish events `0`, and C108 boundary transaction
  identities `70/70`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- TestFlight upload is not part of this action-item batch unless explicitly run
  later as a separate release delivery step.
