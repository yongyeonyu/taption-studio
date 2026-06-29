# RELEASE v01.00.39

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_39
Base branch: `main`
Immediately previous release: `v01.00.38`
Release app version: `01.00.39`
Document version: `01.00.39-ios`
App build number: `95`

## Summary

v01.00.39 adds C124 viewport static text surface pruning for the high-zoom
text-visible NLE path. The approved v01.00.15 playhead/widget UI contract is
unchanged: playhead placement, time widget sizing, subtitle preview sizing, and
touch interaction ownership remain outside this pruning path.

## Changes

- Prunes cached static text composited surfaces to the current viewport source
  rect before drawing them in the subtitle track canvas layer.
- Prevents a zero-surface viewport after C124 pruning from falling back to a
  full static-text tile draw.
- Keeps C119 source surface counters intact while separating C124 resolved,
  drawn, and pruned surface counts.
- Adds compact C124 render packet fields for pruning activity, surface counts,
  pruned ratio, viewport bounds, and owner candidate.
- Extends analyzer and NLE validation runners with C124 evidence gates while
  preserving C103-C123 playback proof gates.
- Bumps the local/device checkpoint to `01.00.39 (95)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c124-focused-tests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c124-static-text-pruning build -quiet`
- C124 changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c124-static-text-surface-pruning-final-r2-20260629T080959Z/`.
- C124 high-zoom text-visible proof passed with failures `[]`,
  display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
  `0`, render packet samples `17`, C119 source/composited/drawn static text
  surface max `48/3/2`, C124 active ratio `0.94`, resolved/drawn/pruned
  surface max `3/2/2`, pruned ratio max `0.67`, cache miss/rebuild/fallback max
  `0/0/0`, playhead/widget violations `0`, CPU p95 `73.4`, and visual
  snapshots captured:
  `ios/Reports/BetaDeviceTest/c124-static-text-surface-pruning-text-visible-r2-20260629T081118Z/`.
- STT/full validation was not run because this slice touched NLE render and
  validation paths only.

## Next Owner

Use the C124 proof to decide whether any remaining NLE CPU owner is retained
packet traversal, off-main text measurement, overlay ownership, diagnostics I/O,
or a newly measured high-zoom static text layout owner. Do not guess the next
owner without fresh proof.
