# RELEASE v01.01.56

Release date: 2026-07-12
Phase: IPAD_DEVICE_VALIDATED_MEASUREMENT_ONLY
Base branch: `codex/first-preview-breakdown-188`
Immediately previous accepted release: `v01.01.54`
Supersedes incomplete unit candidate: `v01.01.55`
Release app version: `01.01.56`
Document version: `01.01.56-ios`
App build number: `188`

## Summary

This candidate decomposes two-finger first-preview latency into pending,
first-move, mode-lock and first-visual stages. New values are normalized to
`0.01ms`; all prior touch-latency fields remain compatible.

## Validation

- version validation and generic build: PASS.
- connected-iPad trackpad gesture policy tests: `47/47` PASS.
- analyzer focused test: PASS.
- connected-iPad XCUITest pinch and internal slice replay: `2/2` PASS.
- pinch first-preview breakdown: total `186.79ms`, classification window
  `155.46ms`, visual after lock `0.29ms`.
- No threshold change is accepted in this measurement-only candidate; manual
  same-direction two-finger slice remains open.
