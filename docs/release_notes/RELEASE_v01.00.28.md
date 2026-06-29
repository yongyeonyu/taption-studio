# RELEASE v01.00.28

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_28
Base branch: `main`
Immediately previous release: `v01.00.27`
Release app version: `01.00.28`
Document version: `01.00.28-ios`
App build number: `84`

## Summary

v01.00.28 is the C105b text-visible playback probe and C114 input-hit-test
preservation checkpoint. It adds a connected-iPad fixture for wider
text-visible NLE playback so future C105b work is selected from nonzero
text-measurement evidence instead of guesswork.

## Highlights

- Adds a Debug/Beta-only NLE text-visible playback probe using
  `TEXT_VISIBLE_PLAYBACK_ZOOM_SCALE`.
- Adds analyzer gates for nonzero C105 static text block, line, and character
  measurement counts.
- Preserves dense C114 input hit-test coverage by keeping a cheap transparent
  tap/select/edit layer for visually reduced subtitle blocks.
- Adds C114 hit-test preservation diagnostics and analyzer failure gates.
- Keeps public UI copy unchanged.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- `cd ios && Scripts/validate_version.sh`
- focused simulator XCTest:
  `TaptionTests`, `TimelineRenderSurfaceStaticCacheTests`
- generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c105b-hit-test-pass-20260629T0938Z/`
  passed `basic_features` and `nle_playback` on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- connected-iPad C105b text-visible snap-on probe:
  `ios/Reports/BetaDeviceTest/c105b-text-visible-snap-on-pass-20260629T0945Z/`
  passed.

## Device Notes

- Changed-feature NLE proof recorded failures `[]`, app version/build
  `01.00.28 (84)`, display/source/observer `120/30/30`, frame drops `0`,
  playback cache rebuilds `0`, render packet samples `16`, CPU p95 `55.2`,
  C114 hit-test-only primitive max `95`, input hit-test primitive max `96`, and
  preservation violation sum `0`.
- C105b text-visible proof recorded failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, render packet samples `17`, C105 static text
  block max `48`, line max `48`, character max `1911`, CPU p95 `99.2`, playback
  cache rebuild events `2`, and cache rebuild events `8`.
- The text-visible run is proof that future C105b optimization should target
  visible text measurement/cache behavior from fresh evidence.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- The C105b text-visible probe intentionally does not require C114 reducer
  activity because visible subtitle text bodies make that reducer inactive.
- STT/full validation was not rerun because no speech owner files changed in
  this checkpoint.
