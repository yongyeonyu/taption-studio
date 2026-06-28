# RELEASE v01.00.25

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_25
Base branch: `main`
Immediately previous release: `v01.00.24`
Release app version: `01.00.25`
Document version: `01.00.25-ios`
App build number: `81`

## Summary

v01.00.25 is the C112 NLE boundary tick-skip owner-selection checkpoint. It keeps
C110/C111 localized playback boundaries, reuses the already-resolved active
subtitle projection for localized boundary payloads, and adds scheduler evidence
that separates intended pixel-threshold display tick coalescing from unexpected
boundary pressure.

## Highlights

- Reuses the current `FrameClockSegmentProjection` when publishing localized
  active-subtitle visual transactions.
- Adds C112 scheduler evidence to timeline playback tick coalescing diagnostics.
- Extends NLE analyzer and device runners so C112 proof is required for dense
  `nle_playback`.
- Keeps `display_fps=120` and source/observer FPS separation unchanged.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- Focused simulator XCTest for localized active-subtitle transaction, C112
  scheduler policy, and version checkpoint.
- Generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected-iPad install/launch on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`:
  `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and
  `ios/Reports/Logs/device-launch.log`.
- Connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`
  passed `basic_features`, `editor_workflow`, and dense snap-on `nle_playback`.
- Connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`.
- NLE analyzer highlights:
  failures `[]`, display `120.0`, source/observer `30.0`, frame drops `0`,
  playback cache rebuilds `0`, render packet samples `17/16`, SwiftUI publish
  events `0`, C112 owner selection ratio `1.0`, unexpected display tick-skip
  count `0`, overlay fanout max `1`, visible density max `96`, CPU p95 `80.6`
  snap-on / `78.5` snap-off, and visual snapshots captured.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not part of this C112 slice unless speech/voice-input
  or release-wide surfaces change.
