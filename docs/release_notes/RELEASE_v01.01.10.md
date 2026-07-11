# RELEASE v01.01.10

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_10
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.09`
Release app version: `01.01.10`
Document version: `01.01.10-ios`
App build number: `142`

## Summary

This owner-validation build hardens Taption Tests result verdicts and adds
owner-free launch paths for Test Console and Help screenshot capture.

## Changes

- Unified run-store verification now fails when terminal workflow status,
  workflow failures, anomalies, or the stored outcome contradict proof rows.
- Internal Debug builds can open Test Console and autorun a selected plan from
  `TAPTION_TEST_CONSOLE_AUTORUN` while reusing the production console path.
- The Help screenshot capture host drives launch-reproducible scenarios through
  accessibility readiness markers and rejects missing, blank, or duplicate PNGs.

## Validation

- Run-store, zero-execution, and Help capture-host Python tests passed 74/74.
- `BetaDeviceTestRunStoreTests` and `TestConsoleAutorunSeamTests` passed 33/33.
- The build 141 failed smoke run now reparses as `workflow_status=FAIL`,
  `verdict=FAIL`, and exits 1 instead of reporting a false pass.
- Generic build, device installation, console UI autorun, and screenshot capture
  evidence are recorded separately for this build.
