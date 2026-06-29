# RELEASE v01.00.38

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_38
Base branch: `main`
Immediately previous release: `v01.00.37`
Release app version: `01.00.38`
Document version: `01.00.38-ios`
App build number: `94`

## Summary

v01.00.38 adds C123 viewport static canvas surface pruning for the subtitle
timeline NLE hot path. The approved v01.00.15 playhead/widget UI contract is
unchanged: playhead placement, time widget sizing, subtitle preview sizing, and
touch interaction ownership remain outside this pruning path.

## Changes

- Prunes cached static canvas fill surfaces to the current viewport source rect
  before passing them to the subtitle track canvas layer.
- Keeps the C122 source-surface resolution counters intact while separating
  resolved, drawn, and pruned C123 surface counts.
- Adds compact C123 render packet fields for pruning activity, surface counts,
  pruned ratio, viewport bounds, and owner candidate.
- Extends analyzer and NLE validation runners with C123 evidence gates while
  preserving C103-C122 playback proof gates.
- Bumps the local/device checkpoint to `01.00.38 (94)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c123-focused-tests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c123-static-canvas-pruning build -quiet`
- C123 changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c123-static-canvas-surface-pruning-final-20260629T1632Z/`.
- C123 high-zoom text-visible proof passed with failures `[]`,
  display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
  `0`, render packet samples `16`, C121/C122 active ratios `0.94/0.94`, C122
  source/painted fill max `96/2`, C123 active ratio `0.94`,
  resolved/drawn/pruned surface max `23/2/22`, pruned ratio max `0.96`,
  cache miss/rebuild/fallback max `0/0/0`, playhead/widget violations `0`,
  CPU p95 `71.3`, and visual snapshots captured:
  `ios/Reports/BetaDeviceTest/c123-static-canvas-surface-pruning-text-visible-20260629T1636Z/`.

## Next Owner

Use the C123 proof to decide whether any remaining NLE CPU owner is retained
packet traversal, off-main text measurement, overlay ownership, or diagnostics
I/O. Do not guess the next owner without fresh proof.
