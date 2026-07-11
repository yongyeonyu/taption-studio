# RELEASE v01.01.26

Release date: 2026-07-12
Phase: DEVICE_VALIDATION_AUTOMATION_HARDENING
Base branch: `main`
Immediately previous release: `v01.01.25`
Release app version: `01.01.26`
Document version: `01.01.26-ios`
App build number: `158`

## Changes

- Makes the physical-device validation runner stage an explicitly supplied
  paired subtitle fixture automatically.
- Captures the zoomed timeline state before returning to fit zoom, preventing
  a valid before/after sequence from being rejected as duplicate evidence.
- Makes physical keyboard/multitouch UI-test diagnostics tolerate the known
  non-queryable `screen.editor` accessibility container while continuing to
  require visible editor child surfaces.

## Validation

- `git diff --check`, version validation and shell syntax checks passed.
- Paired-subtitle harness contract tests passed `9/9`; reactive-body analyzer
  tests passed `9/9`; focused version checkpoint test passed `1/1`.
- Final generic Taption and `Taption Tests` builds passed; logs:
  `ios/Reports/Logs/dex158-final-generic-app-build.log` and
  `ios/Reports/Logs/dex158-final-generic-tests-build.log`.
- Connected-iPad install/launch confirmed `01.01.26 (158)`.
- Full real-device plan passed with assertion/workflow failures `0`, seven
  screenshots, duplicate evidence `0`, and a paired SRT source.
- Multiclip clip-edge transport passed with current-device visual evidence.
- Cut-boundary real drag/add and project-load/playhead selected XCUITests
  passed `2/2`.
- Dense 320-subtitle paired render-spine proof passed without frame drops or
  cache regressions; CPU p95 changed from `100.1%` to `98.9%`.
