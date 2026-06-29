# RELEASE v01.00.29

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_29
Base branch: `main`
Immediately previous release: `v01.00.28`
Release app version: `01.00.29`
Document version: `01.00.29-ios`
App build number: `85`

## Summary

v01.00.29 is the C115 visible-text display-line cache checkpoint. It keeps
visible subtitle text out of repeated display-line recomputation during dense
NLE playback and widens the retained playback render window at high zoom so
the text-visible proof does not rebuild retained playback packets mid-run.

## Highlights

- Adds a retained display-line cache for visible static subtitle timeline text.
- Emits compact C115 cache evidence fields for connected-iPad automation.
- Fails the text-visible playback probe unless C115 cache-hit evidence is
  present during playback.
- Expands the retained playback render window only at high zoom where the
  text-visible probe previously crossed retained tiles.
- Keeps public UI copy unchanged.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- `cd ios && Scripts/validate_version.sh`
- focused simulator XCTest:
  `TaptionTests`, `TimelineRenderSurfaceStaticCacheTests`,
  `SubtitleSegmentRenderWindowTests`, `SubtitleLineDisplayPolicyTests`
- generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- connected-iPad changed-feature proof:
  `ios/Reports/BetaDeviceTest/c115-visible-text-cache-prewarm-pass-20260629T011957Z/`
  passed `basic_features` and `nle_playback` on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- connected-iPad C115 text-visible snap-on proof:
  `ios/Reports/BetaDeviceTest/c115-text-visible-prewarm-snap-on-pass-20260629T012112Z/`
  passed.
- connected-iPad dense snap-off proof:
  `ios/Reports/BetaDeviceTest/c115-dense-nle-snap-off-pass-20260629T012226Z/`
  passed.

## Device Notes

- Changed-feature NLE proof recorded failures `[]`, app version/build
  `01.00.29 (85)`, display/source/observer `120/30/30`, frame drops `0`,
  playback cache rebuilds `0`, render packet samples `17`, CPU p95 `55.4`, C114
  input-hit preservation violation sum `0`, and visual snapshots captured.
- C115 text-visible proof recorded failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
  samples `16`, visible subtitle render node max `96`, C115 playback cache hit
  max `48`, miss max `0`, playhead/widget violations `0`, CPU p95 `98.1`, and
  visual snapshots captured.
- Dense snap-off proof recorded failures `[]`, display/source/observer
  `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
  samples `16`, C114 input-hit preservation violation sum `0`, CPU p95 `54.7`,
  and visual snapshots captured.
- The next evidence-backed CPU owner is a retained/raster static subtitle text
  layer for text-visible playback, not AV playback or diagnostics I/O.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not planned for this checkpoint unless a speech owner
  file changes or device proof exposes a Recognition interaction.
