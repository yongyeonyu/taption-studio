# RELEASE v01.01.49

Release date: 2026-07-12
Phase: SUPERSEDED_AUTOMATION_SEAM
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected/diagnostic predecessors: `v01.01.43 (175)` through `v01.01.48 (180)`
Release app version: `01.01.49`
Document version: `01.01.49-ios`
App build number: `181`

## Summary

This release applies the first edge-auto-scroll tick immediately when the trim
session starts, then continues with CADisplayLink. The device UI assertion now
requires more clip shrink than the raw physical drag can produce by itself.

## Validation

- version, diff, generic app/build-for-testing: pending.
- connected-iPad clock unit tests: PASS.
- coordinate-driven trim drag: the overlapping SwiftUI trim/merge/clip gesture
  arena is not deterministic under XCUI; raw short drag and model commit were
  proven separately, but integrated edge consumption was not. Build `182`
  corrects preview-before-immediate-tick ordering and adds a probe-only replay
  control that drives the same controller/clock/ghost/model path on-device.
