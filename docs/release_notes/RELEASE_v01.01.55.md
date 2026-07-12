# RELEASE v01.01.55

Release date: 2026-07-12
Phase: DEVICE_UNIT_TEST_INCOMPLETE
Base branch: `codex/first-preview-breakdown-187`
Immediately previous validated release: `v01.01.54`
Release app version: `01.01.55`
Document version: `01.01.55-ios`
App build number: `187`

## Summary

This candidate decomposes two-finger first-preview latency into pending,
first-move, mode-lock and first-visual stages while preserving all existing
touch latency fields. The analyzer reports p50/p95/max for each new stage so
classification policy can be separated from recognizer wait and visual
callback cost before optimization.

## Validation

- version validation, analyzer focused test and generic build: PASS.
- connected-iPad policy suite: `46/47` PASS. The only failure was exact
  floating-point comparison (`4.0000000000049` vs `4.0`) in the new test, not a
  gesture-policy product failure. The fields are normalized to `0.01ms` in the
  superseding `01.01.56 (188)` candidate.
