# RELEASE v01.00.23

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_23
Base branch: `main`
Immediately previous release: `v01.00.22`
Release app version: `01.00.23`
Document version: `01.00.23-ios`
App build number: `79`

## Summary

v01.00.23 is the C110 NLE localized boundary visual transaction checkpoint. It
keeps C109 playback-position coalescing and removes ordinary playback boundary
`videoState` publishes by updating the active subtitle visual state through a
localized previous/next subtitle transaction.

## Highlights

- Localizes ordinary playback boundary active-highlight updates to the previous
  and next subtitle cells.
- Keeps scrub preview, timeline drag, and selected-subtitle loop playback on the
  existing immediate publish path.
- Adds C110 analyzer evidence for localized boundary visual transactions,
  affected cell count, and whole-surface videoState invalidation count.
- Extends changed-feature and NLE matrix routing so C110 proof is required for
  NLE playback validation.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- `cd ios && Scripts/validate_version.sh`
- Generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected-iPad focused XCTest:
  `Test-Taption-2026.06.29_02-32-48-+0900.xcresult`, five focused tests
  requested, xcodebuild exited `0`.
- Connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-20260628T173734Z/`
  with `basic_features`, `editor_workflow`, and dense snap-on `nle_playback`
  passed.
- Connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-snap-off-20260628T174322Z/`
  passed.
- Both current-code NLE runs recorded failures `[]`, display `120.0`,
  source/observer `30.0`, frame drops `0`, playback cache rebuilds `0`, render
  packet samples `16`, SwiftUI publish events `0`, C108 boundary transaction
  identities `70/70`, C109 boundary coalescing `70/70`, C110 localized boundary
  ratio `1.0`, affected cell max `2`, and whole-surface videoState invalidation
  max `0`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not part of this C110 slice unless speech/voice-input
  or release-wide surfaces change.
