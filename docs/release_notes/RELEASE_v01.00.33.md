# RELEASE v01.00.33

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_33
Base branch: `main`
Immediately previous release: `v01.00.32`
Release app version: `01.00.33`
Document version: `01.00.33-ios`
App build number: `89`

## Summary

v01.00.33 adds C118 high-zoom render-clock budgeting for text-visible NLE
playback. The checkpoint keeps display capability at 120Hz while coalescing
SwiftUI visual publishes toward source-frame cadence in high-zoom playback.

## Highlights

- Budgets high-zoom timeline render-clock publishes to source-frame cadence
  instead of falling back to the minimum publish delta.
- Adds compact C118 render-clock evidence fields for active budget state,
  source-frame delta, target publish rate, observed publish rate, and owner
  candidate.
- Extends the text-visible NLE probe with C118 high-zoom gates while keeping
  normal changed-feature NLE proof on the existing C117 gates.
- Preserves the v01.00.15 playhead and left/right widget contract.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/PlayheadVisualStateTests -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c118 build -quiet`
- Connected-iPad install/launch:
  `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`
- Connected-iPad changed-feature:
  `ios/Reports/BetaDeviceTest/c118-render-clock-budget-changed-feature-20260629T1301Z/`
- Connected-iPad text-visible snap-on:
  `ios/Reports/BetaDeviceTest/c118-high-zoom-render-clock-text-visible-20260629T1304Z/`

## Device Notes

- C118 changed-feature proof passed `basic_features`, `editor_workflow`, and
  dense snap-on `nle_playback`.
- C118 text-visible proof passed with failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
  samples `17`, C118 active budget records `32`, target publish rate max
  `30.0Hz`, observed publish rate max `28.978Hz`, current-session playhead
  detachment `0`, widget width violations `0`, visual snapshots `2`, and CPU
  p95 `70.3`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not planned unless device proof exposes a speech-path
  interaction.
