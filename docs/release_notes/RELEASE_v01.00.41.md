# RELEASE v01.00.41

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_41
Base branch: `main`
Immediately previous release: `v01.00.40`
Release app version: `01.00.41`
Document version: `01.00.41-ios`
App build number: `97`

## Summary

v01.00.41 adds a boundary-stress proof gate for subtitle-boundary playback hitch
risk and removes per-boundary localized playback primitive filtering from the
active subtitle visual overlay path. The v01.00.15 playhead/widget geometry
contract remains unchanged.

## Changes

- Replaces active-subtitle primitive filtering in
  `SubtitleFrameTrackLocalizedPlaybackVisualLayer` with an ID-indexed lookup.
- Adds analyzer `--require-boundary-stress-gate` thresholds for boundary-near
  tick-skip burst, playback-position publish burst, and CPU p95.
- Wires standard NLE validation and changed-feature NLE proof to require the
  boundary-stress gate. C126 visible/skipped render-node thresholds remain in
  the high-zoom text-visible probe where that window is expected.
- Adds `RUN_DEVICE_PLANS=nle_playback` support to the NLE validation matrix so
  snap-on and snap-off NLE proof can run without dragging STT plans into a
  boundary-only closeout.
- Bumps the local/device checkpoint to `01.00.41 (97)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- Focused simulator version test:
  `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -derivedDataPath build/VersionTestDerivedData-boundary-stress-010041 -quiet`
- Generic iOS build:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-boundary-stress-010041 build -quiet`
- `DRY_RUN=1 RUN_DEVICE_VALIDATION=1 RUN_DEVICE_PLANS=nle_playback ... ios/Scripts/run_nle_validation_matrix.sh`
- Connected-iPad changed-feature proof passed `basic_features` and dense
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/boundary-stress-changed-feature-20260629T0944Z/`.
- Connected-iPad NLE-only matrix proof passed dense snap-on and snap-off:
  `ios/Reports/NLEValidationMatrix/boundary-stress-nle-only-20260629T0946Z/`.
  Snap-on key fields: failures `[]`, display/source/observer `120/30/30`,
  frame drops `0`, playback cache rebuilds `0`, render packet samples `17`,
  boundary crossings `70`, boundary-stress tick/publish/CPU p95 `62/18/56.6`,
  SwiftUI publish events `0`, playhead handle/grip desync `0.0/0.0`, and
  widget width violations `0/0`.
  Snap-off key fields: failures `[]`, display/source/observer `120/30/30`,
  frame drops `0`, playback cache rebuilds `0`, render packet samples `16`,
  boundary crossings `70`, boundary-stress tick/publish/CPU p95 `62/18/55.8`,
  SwiftUI publish events `0`, playhead handle/grip desync `0.0/0.0`, and
  widget width violations `0/0`.
- STT/full validation was not run because this slice touched timeline playback
  visual lookup and validation gates only.

## Next Owner

Use the new boundary-stress proof before making further subtitle-boundary hitch
claims. If boundary CPU or publish bursts still fail on iPad, the next bounded
owner is the playback boundary projection/visual transaction path, not
playhead/widget geometry.
