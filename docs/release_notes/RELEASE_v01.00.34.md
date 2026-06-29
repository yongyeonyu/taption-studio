# RELEASE v01.00.34

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_34
Base branch: `main`
Immediately previous release: `v01.00.33`
Release app version: `01.00.34`
Document version: `01.00.34-ios`
App build number: `90`

## Summary

v01.00.34 adds C119 static text composited-surface caching for text-visible
NLE playback. The checkpoint keeps the existing C116 per-subtitle text tile
cache, then composites stable tiles into page-sized static surfaces so playback
draws fewer retained text images.

## Highlights

- Adds page-bounded static text composited surfaces above the retained C116 tile
  cache.
- Adds compact C119 evidence fields for surface activity, source tile count,
  composited draw count, tile draw reduction, surface cache hit/miss/rebuild,
  fallback, eviction, and stability key.
- Extends the text-visible NLE probe with C119 gates while preserving C114,
  C116, C117, and C118 regression guards.
- Keeps the v01.00.15 playhead and left/right widget contract unchanged.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -derivedDataPath build/DerivedData-c119-surface-test-r2 -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c119-guard build -quiet`
- Connected-iPad changed-feature:
  `ios/Reports/BetaDeviceTest/c119-static-text-surface-cache-guard-changed-feature-20260629T1344Z/`
- Connected-iPad text-visible snap-on:
  `ios/Reports/BetaDeviceTest/c119-static-text-surface-cache-guard-text-visible-20260629T1345Z/`

## Device Notes

- C119 changed-feature proof passed `basic_features` and dense snap-on
  `nle_playback`.
- C119 text-visible proof passed with failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
  samples `16`, C119 source tiles max `48`, composited draw max `3`, tile draw
  reduction max `45`, reduction ratio max `0.94`, playback surface cache
  miss/rebuild/fallback max `0`, surface stability changes `0`, current-session
  playhead detachment `0`, widget width violations `0`, visual snapshots `2`,
  and CPU p95 `71.1`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not planned unless device proof exposes a speech-path
  interaction.
