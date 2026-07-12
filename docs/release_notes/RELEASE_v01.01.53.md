# RELEASE v01.01.53

Release date: 2026-07-12
Phase: DEVICE_METRIC_INCOMPLETE
Base branch: `codex/interaction-signpost-185`
Immediately previous validated release: `v01.01.52`
Release app version: `01.01.53`
Document version: `01.01.53-ios`
App build number: `185`

## Summary

This candidate wraps actual scrub, subtitle drag and playback lifecycles in
animation signpost intervals under `com.taption.perf/interaction`. It also logs
paired interval start/completion records and adds an `XCTOSSignpostMetric` test
that drives the real global-canvas scrub surface. Public Release remains
iPad-only.

## Validation

- vocabulary tests `6/6` and generic build: PASS.
- connected-iPad actual install: `01.01.53 (185)`.
- first scrub metric test function: PASS, but extracted custom metrics were
  empty because the test drove `SubtitleGlobalCanvasView` while the initial
  interval owner was only `TimelineViewportCanvas`. This candidate is not the
  accepted interaction-metric proof and is superseded by `01.01.54 (186)`.
