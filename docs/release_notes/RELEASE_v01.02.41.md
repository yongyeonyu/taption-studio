# RELEASE v01.02.41

Release app version: `01.02.41`
Document version: `01.02.41-ios`
App build number: `273`

## Changes

- Removes per-silence-row formatted String allocation and UUID parsing from cold timeline-row generation while preserving the historical UUID bytes.
- Preallocates the maximum expected timeline-row capacity for dense subtitle documents.
- Retains the `01.02.40 (272)` triangle-zoom interaction timing instrumentation and the DEBUG-only cold-cache substage profiler.

## Validation

- Historical formatted silence UUID and direct-byte UUID results match for normal and extreme frame ranges.
- Timeline rows, sorted-hint, and timeline-cache splice focused tests PASS.
- Connected-iPad 30-minute / 1,000-subtitle cold p95 improved from `12.120ms` to `9.542ms`.
- Timeline-row p95 improved from `4.960ms` to `2.538ms`; D1 supported edit rebuilds remained `0`.
