# RELEASE v01.01.54

Release date: 2026-07-12
Phase: IPAD_DEVICE_VALIDATED_IPHONE_PENDING
Base branch: `codex/interaction-signpost-186`
Immediately previous accepted release: `v01.01.52`
Supersedes incomplete metric candidate: `v01.01.53`
Release app version: `01.01.54`
Document version: `01.01.54-ios`
App build number: `186`

## Summary

This candidate instruments both timeline viewport and actual global-canvas
scrub owners, subtitle drag lifecycles and playback lifecycles with animation
signpost intervals under `com.taption.perf/interaction`. It adds paired JSONL
start/completion logs and a real global-canvas `XCTOSSignpostMetric` test.
Public Release remains iPad-only.

## Validation

- version validation and generic build: PASS.
- connected-iPad PerfSignpost tests: `6/6` PASS.
- interaction analyzer unit tests: `4/4` PASS.
- connected-iPad real scrub metric: `1/1` PASS; five measurements, frame-rate
  mean `47.73fps`, hitch-ratio mean `6.80ms/s`, duration mean `2.208s`.
- metric/app JSONL fail-closed analyzer: PASS, six paired intervals including
  warm-up.
- connected-iPad scrub responsiveness: `1/1` PASS, six monotonic frame samples
  `64 -> 217`.
- connected-iPhone proof remains unavailable; public Release stays iPad-only.
