# RELEASE v01.00.67

Release date: 2026-07-08
Phase: IOS_EDITOR_RELEASE_V01_00_67
Base branch: `main`
Immediately previous release: `v01.00.66`
Release app version: `01.00.67`
Document version: `01.00.67-ios`
App build number: `124`

## Summary

v01.00.67 packages the A1 cache-generation hoist follow-up gates and the
reactive-body device-proof harness fix for TestFlight-based iPad validation.
The build keeps the product runtime source from the KPD closeout unchanged and
focuses on script, test, and release-proof readiness.

## Changes

### Performance gates
- Adds defensive parity tests between `PerfSignpost.Cache` and the
  reactive-body analyzer cache list.
- Re-baselines the NLE cache-lane freeze gate for
  `SubtitleFrameTrackCacheGeneration`.
- Adds a scroll-invariance test for `TimelineViewportFrameGeometry.xPosition`
  to protect the visible-layout generation token.

### Device-proof harness
- Aligns `run_beta_device_test.sh` reactive-body label and trace environment
  with `AISS_NLE_RENDER_SPINE` for paired off/on device runs.
- Records the corrected benchmark input as each run's
  `automation-latest.jsonl`, not `beta-device-test.jsonl`.
- Keeps the item 1 performance closeout honest: source/device-free gates are
  complete, while runtime acceptance still requires connected-iPad proof.

### Agent operations
- Updates local agent rules so KPD uses owner-mediated manual chat handoff and
  Jammini/Antigravity is excluded from active routing.

## Validation

- `git diff --check` passed.
- `bash -n ios/Scripts/run_beta_device_test.sh` passed.
- Focused Python tests passed:
  `test_run_beta_device_test_nle_flags`,
  `test_audit_av1_current_path`,
  `test_audit_nle_cache_lane_freeze`, and
  `test_analyze_reactive_body_reeval_cost`.
- `TimelineViewportLayoutTests` passed on iPad Air 11-inch (M4) simulator.
- Archive succeeded:
  `ios/Reports/Archives/Taption-01.00.67-124.xcarchive`.
- Export succeeded:
  `ios/Reports/TestFlightExport/01.00.67-124/Taption.ipa`.
- TestFlight upload succeeded and processed as `VALID` / `INTERNAL_ONLY`.
  Delivery UUID: `31e627be-7ff5-45ee-b2a5-de9a76903ba2`.
  Upload log: `ios/Reports/Logs/testflight-upload-01.00.67-124.log`.
