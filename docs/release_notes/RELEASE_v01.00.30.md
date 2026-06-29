# RELEASE v01.00.30

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_30
Base branch: `main`
Immediately previous release: `v01.00.29`
Release app version: `01.00.30`
Document version: `01.00.30-ios`
App build number: `86`

## Summary

v01.00.30 restores and hardens the 01.00.15-style playhead time/frame widget
contract. The left time/frame widget now has enough bootstrap width for its
measured intrinsic text, while the right subtitle preview keeps one-line text
unwrapped and explicit two-line text wrapped.

## Highlights

- Raises the playhead time/frame widget minimum width from `92pt` to `108pt`.
- Keeps playhead line, handle, red slice grip, time/frame widget, and subtitle
  preview in one placement transaction.
- Adds analyzer gates that fail when measured widget text can fit in the
  viewport but the applied widget width is smaller than the measured width.
- Records the 01.00.15 playhead/widget acceptance rule in
  `lesson_n_learned.md`.
- Keeps public UI copy unchanged.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- `cd ios && Scripts/validate_version.sh`
- focused simulator XCTest:
  `TaptionTests/PlayheadVisualStateTests`
- generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`

## Device Notes

- Connected-iPad changed-feature proof passed `basic_features` and dense
  snap-on `nle_playback`:
  `ios/Reports/BetaDeviceTest/playhead-widget-width-108-final-20260629T015103Z/`.
- The dense `nle_playback` analyzer recorded failures `[]`, app version/build
  `01.00.30 (86)`, display/source/observer `120/30/30`, frame drops `0`,
  playback cache rebuilds `0`, render packet samples `17`, time widget applied
  width min `108.0`, measured width max `100.5`, time
  applied-below-measured count `0`, subtitle preview applied width min `220.0`,
  measured width max `227.5`, subtitle applied-below-measured count `0`,
  handle/grip line desync max `0.0`, handle rail violations `0`, idle grip
  detach count `0`, SwiftUI publish events `0`, CPU p95 `55.3`, and visual
  snapshots captured.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not planned because no speech owner files changed.
