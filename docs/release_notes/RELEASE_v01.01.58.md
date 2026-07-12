# RELEASE v01.01.58

Release date: 2026-07-12
Phase: DEVICE_VALIDATED
Base branch: `codex/pinch-threshold-counterfactual-190`
Immediately previous validated release: `v01.01.57`
Release app version: `01.01.58`
Document version: `01.01.58-ios`
App build number: `190`

## Summary

This candidate records first-move-relative crossing times for `0.5%`, `1.0%`,
`1.5%` and `2.0%` pinch scale thresholds, but only after distance and both
dominance guards are already true. No production gesture threshold changes.

## Validation

- version validation PASS and generic iOS build PASS.
- analyzer focused test PASS.
- connected iPad policy tests: `49/49` PASS.
- connected iPad physical-multitouch XCUITest: `1/1` PASS.
- installed app metadata: `01.01.58 (190)`.
- current-session counterfactual crossing times after first move:
  `0.5%=8.29ms`, `1.0%=50.01ms`, `1.5%=150.17ms`, `2.0%=158.55ms`.
- evidence: `docs/validation_evidence/pinch_threshold_counterfactual_v01.01.58.md`.
