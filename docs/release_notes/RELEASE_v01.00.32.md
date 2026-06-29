# RELEASE v01.00.32

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_32
Base branch: `main`
Immediately previous release: `v01.00.31`
Release app version: `01.00.32`
Document version: `01.00.32-ios`
App build number: `88`

## Summary

v01.00.32 adds C117 boundary publish reduction and attribution evidence for
text-visible NLE playback. The checkpoint keeps the v01.00.15 visible editor
contract, including the restored playhead handle and left/right playhead widget
layout, while narrowing the remaining CPU owner with boundary publish,
render-clock, and compositor proof fields.

## Highlights

- Coalesces boundary-near playback position publishes after localized boundary
  sync when playback is not in a direct drag/scrub path.
- Adds compact C117 fields for boundary position publish attempts, suppressions,
  sent publishes, and the active suppression window.
- Adds C117 render-clock surface fields for zoom, content width, body publish
  count, pixel-threshold skips, and publish rate.
- Adds C117 compositor attribution fields for static canvas, static text tile,
  dynamic overlay, localized playback overlay, stability key, and owner
  candidate.
- Extends analyzer gates and device runners so C117 evidence is required in
  NLE playback proof without treating dynamic compositor-key changes as a
  failure by themselves.

## Validation

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_nle_text_visible_playback_probe.py`
- generic iOS build:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -derivedDataPath build/GenericBuildDerivedData-c117-final build -quiet`
- focused simulator XCTest:
  `TaptionTests/PlayheadVisualStateTests`
- focused simulator XCTest:
  `TaptionTests/ContentViewModelTests/playbackTickCoalescesDuplicateLivePositionFramePublisher`
- focused simulator XCTest:
  `TaptionTests/ContentViewModelTests/playbackBoundaryTransactionLocalizesVisualActiveSubtitleWithoutVideoStatePublish`
- focused simulator XCTest:
  `TaptionTests/ContentViewModelTests/playbackBoundaryReducerBypassesDuringTimelineDragSession`

## Device Notes

- Connected-iPad install/launch succeeded on
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`:
  `ios/Reports/Logs/device-build.log`, `ios/Reports/Logs/device-install.log`,
  and `ios/Reports/Logs/device-launch.log`.
- Connected-iPad changed-feature proof passed `basic_features` and
  `nle_playback`:
  `ios/Reports/BetaDeviceTest/c117-boundary-publish-attribution-pass-20260629T1236Z/`.
- Connected-iPad text-visible snap-on proof passed:
  `ios/Reports/BetaDeviceTest/c117-text-visible-detachment-clean-pass-20260629T1239Z/`.
  The NLE analyzer recorded failures `[]`, display/source/observer
  `120.0/30.0/30.0`, frame drops `0`, playback cache rebuilds `0`, render
  packet samples `16`, C117 boundary publish suppressed max `33`, sent max `0`,
  C117 render-clock records `32`, compositor records `16`, unknown owner
  candidates `{}`, playhead handle/grip desync max `0`, time widget
  applied-below-measured count `0`, subtitle preview applied-below-measured
  count `0`, and current-session `playhead_overlay_detachment_detected` count
  `0`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- STT/full validation is not planned unless device proof exposes a speech-path
  interaction.
