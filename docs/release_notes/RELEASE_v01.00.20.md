# RELEASE v01.00.20

Release date: 2026-06-29
Phase: IOS_EDITOR_RELEASE_V01_00_20
Base branch: `main`
Immediately previous release: `v01.00.19`
Release app version: `01.00.20`
Document version: `01.00.20-ios`
App build number: `76`

## Summary

v01.00.20 is the C107b NLE playback checkpoint. It keeps the public product
surface unchanged while separating high-frequency playback diagnostics and edit
selection publish pressure from the 120 Hz visual playback path.

## Highlights

- Preserves `display_fps=120` and the existing playhead rendering cadence.
- Coalesces clean playback-time frame/time widget placement diagnostics while
  keeping anomaly, layout-change, paused, and scrub/edit evidence immediate.
- Defers automatic playback selected-subtitle publishes during ordinary
  playback while preserving active subtitle highlight and flushing selection on
  playback stop.
- Adds C107b analyzer gates and validation-runner arguments for real-device NLE
  proof.

## Validation

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_nle_validation_matrix.py ios/Scripts/test_run_changed_feature_device_validation.py`
- Focused Swift tests for playhead placement diagnostics and playback selection
  coalescing.
- `cd ios && Scripts/validate_version.sh`
- Connected-iPad C107b validation proof is recorded in
  `docs/quality_validation/test_result.md`.
- Connected-iPad focused C107b XCTest:
  `Test-Taption-2026.06.29_00-55-11-+0900.xcresult`, passed `7`, failed `0`.
- Connected-iPad changed-feature runtime proof:
  `ios/Reports/BetaDeviceTest/c107b-changed-feature-final-20260628T155647Z/`.
- Connected-iPad snap-off runtime proof:
  `ios/Reports/BetaDeviceTest/c107b-dense-snap-off-final-20260628T160034Z/`.

## Notes

- This checkpoint is behavior proof, not App Store delivery proof.
- TestFlight upload is not part of this action-item batch unless explicitly run
  later as a separate release delivery step.
