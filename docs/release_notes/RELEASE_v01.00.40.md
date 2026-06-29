# RELEASE v01.00.40

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_40
Base branch: `main`
Immediately previous release: `v01.00.39`
Release app version: `01.00.40`
Document version: `01.00.40-ios`
App build number: `96`

## Summary

v01.00.40 adds C125 viewport static text source pruning plus C126 high-zoom
retained render-window tightening for the text-visible NLE path. Hit-test
coverage and the approved v01.00.15 playhead/widget UI contract remain guarded.

## Changes

- Tightens the high-zoom playback retained render window to keep the
  text-visible path inside the CPU target while preserving hit-test coverage.
- Limits static text source preparation to the current viewport with one
  viewport of padding on each side.
- Preserves active, selected, editing, dragged, selection, merge, overlap, and
  boundary-adjusted subtitles outside the C125 source window.
- Feeds the pruned static text source set into C115 display-line reuse, C116
  raster tiles, and C119 composited static text surfaces.
- Adds C125 render packet fields for baseline/prepared/skipped source block
  counts, skipped ratio, critical preservation count, source window bounds, and
  owner candidate.
- Extends analyzer and NLE validation runners with C125/C126 evidence gates,
  including visible render-node and skipped-node thresholds.
- Bumps the local/device checkpoint to `01.00.40 (96)`.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- Focused Swift tests for `SubtitleSegmentRenderWindowTests`,
  `TimelineRenderSurfaceStaticCacheTests`, and the version checkpoint.
- Generic iOS build:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c126-highzoom-retained-window-final build -quiet`
- Connected iPad changed-feature proof passed `basic_features` and dense
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-changed-feature-20260629T090929Z/`.
- Connected iPad high-zoom text-visible proof passed:
  `ios/Reports/BetaDeviceTest/c126-highzoom-retained-window-text-visible-final-20260629T090704Z/`.
  Key fields: failures `[]`, display/source/observer `120/30/30`, frame drops
  `0`, CPU p95 `63.2`, visible render nodes max `66`, skipped render nodes max
  `64`, render packet samples `16`, C125 prepared source max `22`, C125 skipped
  ratio max `0.47`, C119 source/composited/drawn max `22/3/2`, C122 source fill
  primitive max `66`, cache miss/rebuild/fallback max `0/0/0`, bounded playback
  cache rebuild events `2`, playhead/widget violations `0`, and visual
  snapshots captured.

## Next Owner

Use fresh post-C126 proof before selecting any further high-zoom NLE owner. CPU
is below the `65` target in the current text-visible proof; if a future run
regresses, choose from retained-window transitions, surface-cache churn,
off-main text measurement, overlay ownership, or diagnostics I/O.
