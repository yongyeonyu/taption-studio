# RELEASE v01.01.59

Release date: 2026-07-12
Phase: DEVICE_VALIDATED
Base branch: `codex/pinch-threshold-optimization-191`
Immediately previous validated release: `v01.01.58`
Release app version: `01.01.59`
Document version: `01.01.59-ios`
App build number: `191`

## Summary

Lower the production two-finger pinch scale threshold from `2.0%` to `0.5%`.
The existing minimum distance, centroid-dominance, and vertical-dominance guards
remain unchanged. Vertical slice classification still has priority.

## Validation

- version validation and generic iOS build: PASS.
- connected-iPad policy tests: `52/52` PASS, including production lock,
  centroid-drift noise, and vertical-slice ambiguity boundaries.
- connected-iPad pinch XCUITest: `1/1` PASS.
- connected-iPad deterministic slice replay: `1/1` PASS; request, source,
  mode, visual, drag summary, and model commit present.
- first preview: `186.23ms -> 40.55ms`.
- first move to mode lock: `158.78ms -> 10.45ms`.
- mode lock to first preview: `0.12ms`.
- installed app metadata: `01.01.59 (191)`.
- evidence: `docs/validation_evidence/pinch_threshold_optimization_v01.01.59.md`.

The deterministic slice replay is not a substitute for the owner's manual
same-direction two-finger slice proof, which remains open.
