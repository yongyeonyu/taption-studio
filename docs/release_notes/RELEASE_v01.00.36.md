# RELEASE v01.00.36

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_36
Base branch: `main`
Immediately previous release: `v01.00.35`
Release app version: `01.00.36`
Document version: `01.00.36-ios`
App build number: `92`

## Summary

v01.00.36 adds C121 viewport layer clipping/reduction for the subtitle timeline
NLE hot path. The approved v01.00.15 playhead/widget UI contract is unchanged:
hit-test overlays, boundary handles, playhead line/handle/grip alignment, and
time/subtitle widgets stay on the existing coordinate contract.

## Changes

- Localizes the subtitle track's four paint-only layers to the visible viewport:
  static canvas, localized playback visual layer, dynamic overlay layer, and
  retained static text layer.
- Keeps interactive overlays, hit testing, selection, text editing, boundary
  handles, and playhead/widget placement in the existing content coordinate
  system.
- Adds compact C121 render packet fields for viewport layer width/origin,
  before/after full-width layer count, clipped layer count, draw-area reduction,
  visible content coverage, hit-test preservation, and owner candidate.
- Extends the analyzer and NLE proof runners with C121 evidence gates while
  keeping C114-C120 gates active.
- Bumps the local/device checkpoint to `01.00.36 (92)`.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c121-layer-clipping-test -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c121-version-test-rerun -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c121-layer-clipping build -quiet`
- C121 changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c121-viewport-layer-clipping-final-20260629T1502Z/`.
- C121 text-visible proof passed with failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
  samples `16`, C120 content/viewport ratio max `100.0`, C120 full-width layer
  draw-area ratio max `400.0`, C121 active records `15`, after full-width layer
  count max `0`, viewport layer draw-area ratio max `4.0`, full-width draw-area
  reduction ratio max `0.99`, visible content coverage min `1.0`, hit-test
  overlay not-preserved count `0`, playhead/widget violations `0`, CPU p95
  `72.0`, and visual snapshots captured:
  `ios/Reports/BetaDeviceTest/c121-viewport-layer-clipping-final-text-visible-20260629T1504Z/`.

## Next Owner

C121 removes the full-width layer-span owner. The next evidence-backed NLE owner
is remaining viewport-local static canvas paint/cache attribution: prove whether
the clipped canvas still redraws too many static fill primitives before adding a
viewport-page/cache reducer.
