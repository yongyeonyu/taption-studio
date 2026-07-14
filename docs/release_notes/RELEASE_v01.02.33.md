# RELEASE v01.02.33

Release app version: `01.02.33`
Document version: `01.02.33-ios`
App build number: `265`

## Changes

- Retains the 30-minute / 1,000-subtitle viewport-windowing, edit-range
  load-on-settle, diff undo, predicted-preview and background-yield changes
  introduced in the preceding device checkpoint.
- Removes redundant ordering passes and duplicate frame conversion work from
  the cold timeline cache build while preserving unsorted-input behavior.
- Reuses already staged large media for paired device A/B runs while resetting
  only the proof log, avoiding repeated multi-gigabyte device transfers.

## Validation

- Subtitle timeline row, frame index and segment index focused tests PASS.
- Full focused viewport/render-window/undo/predicted-touch/resource/VAD/cut and
  timeline-index regressions PASS; generic and Release builds PASS.
- Connected-iPad 30-minute / 1,000-subtitle proof reduced materialized editor
  rows `2,000 -> 75`, limited moving timeline bodies to the exact visible count,
  and improved cold timeline p95 `13.793 -> 12.090 ms` while holding `120Hz`.
- Cold p95 remains above the `8.33 ms` target, so the automation reports the one
  expected acceptance failure and the residual stays OPEN. This note does not
  claim TestFlight upload or public App Store readiness.
