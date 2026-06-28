# RELEASE v01.00.22

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_22
Base branch: `main`
Immediately previous release: `v01.00.21`
Release app version: `01.00.22`
Document version: `01.00.22-ios`
App build number: `78`

## Summary

v01.00.22 is the C109 NLE boundary reducer checkpoint. It keeps the 120 Hz
display cadence while coalescing playback position publishes so subtitle
boundary transactions do not send a separate live-position anchor when the same
tick already publishes the full boundary video state.

## Highlights

- Coalesces ordinary playback position anchors to a model-update cadence while
  preserving display-link interpolation.
- Coalesces boundary live-position publishes into the boundary video-state
  transaction.
- Adds C109 analyzer evidence for playback position coalescing, boundary
  coalescing, boundary-near publish bursts, and boundary-near tick-skip bursts.
- Extends changed-feature and NLE matrix routing so C109 proof is required for
  NLE playback validation.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- `cd ios && Scripts/validate_version.sh`
- Generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected-iPad focused XCTest:
  `Test-Taption-2026.06.29_02-08-54-+0900.xcresult`, five focused tests
  requested, xcodebuild exited `0`.
- Connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-20260629T0210Z/`
  with `basic_features` and dense snap-on `nle_playback` passed.
- Connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-snap-off-20260629T0212Z/`
  passed.
- Both current-code NLE runs recorded failures `[]`, display `120.0`,
  source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`, render
  packet samples `16`, SwiftUI publish events `0`, C108 boundary transaction
  identities `70/70`, and C109 boundary position coalescing `70/70`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- TestFlight upload is not part of this action-item batch unless explicitly run
  later as a separate release delivery step.
