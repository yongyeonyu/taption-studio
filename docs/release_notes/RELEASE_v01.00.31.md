# RELEASE v01.00.31

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_31
Base branch: `main`
Immediately previous release: `v01.00.30`
Release app version: `01.00.31`
Document version: `01.00.31-ios`
App build number: `87`

## Summary

v01.00.31 moves non-editing static subtitle timeline text into a retained
raster tile layer for text-visible NLE playback. Editing and gesture hit-test
surfaces remain SwiftUI-owned, while stable subtitle glyph paint is cached and
drawn through the timeline canvas.

## Highlights

- Adds a retained static subtitle text raster cache keyed by text, display
  lines, geometry, font size, display scale, and text color state.
- Draws cached static subtitle text tiles in `SubtitleSegmentTrackStaticTextLayer`.
- Preserves editing, drag, long-press, merge, and selection exception paths.
- Adds C116 automation fields for layer activity, primitive count, remaining
  SwiftUI static text bodies, cache hit/miss/rebuild/fallback, and stability key.
- Extends the text-visible NLE playback analyzer gate to require C116 proof.
- Raises the subtitle preview widget bootstrap/minimum width to `240pt` so
  measured one-line preview text is not clipped before measurement settles.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- `cd ios && Scripts/validate_version.sh`
- focused simulator XCTest:
  `TaptionTests/TimelineRenderSurfaceStaticCacheTests`
- focused simulator XCTest:
  `TaptionTests/PlayheadVisualStateTests`
- generic iOS build

## Device Notes

- Connected-iPad install/launch passed:
  `ios/Reports/Logs/c116-device-install-launch.log`.
- Connected-iPad changed-feature proof passed `basic_features` and dense
  snap-on `nle_playback`:
  `ios/Reports/BetaDeviceTest/c116-retained-static-text-layer-preview240-changed-feature-final-20260629T023011Z/`.
- Connected-iPad C116 text-visible snap-on proof passed:
  `ios/Reports/BetaDeviceTest/c116-retained-static-text-raster-preview240-snap-on-20260629T022459Z/`.
- The text-visible analyzer recorded failures `[]`, app version/build
  `01.00.31 (87)`, display/source/observer `120/30/30`, frame drops `0`,
  playback cache rebuilds `0`, render packet samples `16`, C116 playback raster
  cache hit max `48`, miss/rebuild/fallback max `0`, stability-key changes `0`,
  retained static text primitive max `48`, SwiftUI static text body max `0`,
  subtitle preview applied width min `240.0`, measured width max `227.5`,
  subtitle preview applied-below-measured count `0`, time widget
  applied-below-measured count `0`, CPU p95 `93.5`, and visual snapshots
  captured.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not planned unless device proof exposes a speech-path
  interaction.
