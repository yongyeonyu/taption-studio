# RELEASE v01.01.57

Release date: 2026-07-12
Phase: IPAD_DEVICE_VALIDATED_MEASUREMENT_ONLY
Base branch: `codex/two-finger-decision-trace-189`
Immediately previous validated release: `v01.01.56`
Release app version: `01.01.57`
Document version: `01.01.57-ios`
App build number: `189`

## Summary

This candidate records the first delivered and mode-lock two-finger decision
inputs: centroid translation, distance/scale delta and each slice/pinch
condition. Existing gesture decisions call the same trace function, so policy
logic is not duplicated and no threshold changes are made.

## Validation

- version validation and generic build: PASS.
- connected-iPad trackpad gesture policy tests: `49/49` PASS.
- analyzer focused test: PASS.
- connected-iPad XCUITest pinch trace: `1/1` PASS.
- sole first-decision blocker: `pinch_scale_met`; scale `0.376%` first,
  `2.045%` at lock, classification `153.39ms`.
- No gesture threshold is changed in this measurement-only candidate.
