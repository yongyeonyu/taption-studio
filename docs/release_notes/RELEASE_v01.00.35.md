# RELEASE v01.00.35

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_35
Base branch: `main`
Immediately previous release: `v01.00.34`
Release app version: `01.00.35`
Document version: `01.00.35-ios`
App build number: `91`

## Summary

v01.00.35 adds C120 viewport-overdraw attribution for NLE playback owner
selection after C119 reduced retained static text tile fanout. This checkpoint is
diagnostics-only: it does not change the approved v01.00.15 playhead/widget UI
contract.

## Changes

- Adds compact C120 render packet fields for viewport width, content width,
  visible content range, content-to-viewport ratio, full-width timeline layer
  count, full-width layer draw-area ratio, and owner candidate.
- Extends `analyze_device_timeline_log.py` with C120 required-field, owner
  candidate, and ratio gates.
- Extends text-visible NLE proof and changed-feature/matrix NLE validation
  wiring with C120 evidence requirements while keeping C114-C119 gates active.
- Bumps the local/device checkpoint to `01.00.35 (91)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c120-overdraw-test -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c120-overdraw build -quiet`
- C120 changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c120-viewport-overdraw-changed-feature-pass-20260629T1421Z/`.
- C120 text-visible proof passed with failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
  samples `16`, C120 content/viewport ratio max `100.0`, full-width timeline
  layer count max `4`, full-width layer draw-area ratio max `400.0`, owner
  candidates `full_width_timeline_layers:15, none:1`, playhead/widget width
  violations `0`, CPU p95 `73.7`, and visual snapshots captured:
  `ios/Reports/BetaDeviceTest/c120-viewport-overdraw-text-visible-20260629T1423Z/`.

## Next Owner

C120 selects full-width timeline layer clipping/reduction as the next
evidence-backed NLE owner. AV/video decode, render-clock fanout, and C119 static
text surface caching are not the current next owner.
