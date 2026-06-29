# RELEASE v01.00.37

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_37
Base branch: `main`
Immediately previous release: `v01.00.36`
Release app version: `01.00.37`
Document version: `01.00.37-ios`
App build number: `93`

## Summary

v01.00.37 adds C122 viewport-page static canvas fill surface caching and
attribution for the subtitle timeline NLE hot path. The approved v01.00.15
playhead/widget UI contract is unchanged: handle alignment, time/subtitle
widget sizing, and interaction overlays remain on the existing coordinate
contract.

## Changes

- Converts visible static subtitle fill primitives into cached viewport-page
  image surfaces before Canvas drawing.
- Keeps hit testing, selection, editing, dragged blocks, boundary handles, and
  playhead/widget placement outside the static fill cache path.
- Adds compact C122 render packet fields for source and painted primitive
  counts, visible fill count, paint reduction, cache hit/miss/rebuild/fallback,
  cache stability, and owner candidate.
- Extends the analyzer and NLE proof runners with C122 evidence gates while
  keeping C114-C121 gates active.
- Bumps the local/device checkpoint to `01.00.37 (93)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c122-focused-tests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c122-static-canvas-final build -quiet`
- C122 changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c122-static-canvas-surface-cache-final-20260629T1600Z/`.
- C122 high-zoom text-visible proof passed with failures `[]`,
  display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
  `0`, render packet samples `17`, C121 active-record ratio `0.94`, C122
  active-record ratio `0.94`, source fill primitive max `96`, painted fill
  primitive max `23`, reduction count max `73`, reduction ratio max `0.76`,
  cache hit max `23`, cache miss/rebuild/fallback max `0/0/0`, cache stability
  key changes `0`, playhead/widget violations `0`, CPU p95 `76.4`, and visual
  snapshots captured:
  `ios/Reports/BetaDeviceTest/c122-static-canvas-surface-cache-text-visible-20260629T1558Z/`.

## Next Owner

C122 removes the remaining static fill Canvas primitive redraw owner from the
current proof. The next NLE owner must be selected from fresh post-C122 proof.
