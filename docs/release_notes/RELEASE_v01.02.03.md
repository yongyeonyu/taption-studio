# RELEASE v01.02.03

Release app version: `01.02.03`
Document version: `01.02.03-ios`
App build number: `235`

## Scope

- Retains the low-zoom empty text-layout fast path as an internal, launch-frozen experiment.
- Leaves `AISS_NLE_EMPTY_TEXT_PASS_FAST_PATH` default OFF because the current-device same-binary A/B did not improve whole-process CPU p95.
- Bypasses the experimental eligibility scan itself while default OFF, preserving the original production text-layout path.
- Does not change visible UI, text rendering, editing, project data or export behavior.

## Validation

- Same-binary 233 A/B, 180-second media and 320 subtitles: cache misses `25 -> 1` in both pairs, but CPU p95 median `100.35% -> 100.60%`; frame drops `0 -> 0`. The experiment was not promoted.
- Connected-iPad focused cache/text visibility/render-surface tests: `75/75 PASS` (`ios/Reports/XCResult/optimize-empty-text-dark-focused-235.xcresult`).
- Debug generic iOS build: PASS (`ios/Reports/Logs/optimize-empty-text-dark-debug-235.log`).
- Release generic iOS build: PASS (`ios/Reports/Logs/optimize-empty-text-dark-release-235.log`).
- Installed build `01.02.03 (235)`, default-off 320-subtitle playback workflow completed with frame drops `0`; normal app launch PASS (`ios/Reports/Logs/optimize-empty-text-dark-final-launch-235.log`).
- Script tri-state contract: `10/10 PASS` (`python3 -m unittest ios/Scripts/test_run_beta_device_test_nle_flags.py`).
- Evidence: `docs/validation_evidence/optimize_empty_text_pass_experiment_20260713.md`.
