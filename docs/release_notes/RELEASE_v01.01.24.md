# RELEASE v01.01.24

Release date: 2026-07-12
Phase: INTEGRATED_REAL_TOUCH_PROGRESS_STORAGE_V01_01_24
Base branch: `main`
Immediately previous release: `v01.01.23`
Release app version: `01.01.24`
Document version: `01.01.24-ios`
App build number: `156`

## Summary

This internal validation build consolidates the latest development branch and
repairs the remaining selected real-touch orchestration and progress-feedback
gaps before connected-iPad verification.

## Changes

- Keeps explicitly selected UI tests in the real-touch lane and maps every
  available result identifier back to the Taption Tests tiles.
- Gives Auto Caption preparation bounded visible progress before real packets
  begin, while preserving smooth packet-driven fill updates.
- Moves edge-clipped cut-boundary pins toward the screen interior during the
  real-touch test and records ruler coordinates, hit selection, and consumed
  frame conversion.
- Lets the ruler own its full touch strip while cut-boundary editing is active,
  so both pin drags and empty-ruler long presses bypass the parent scrub layer.
- Records project-open test lifecycle checkpoints so runner termination remains
  distinguishable from a product assertion failure.
- Removes a generated Python bytecode artifact and ignores future bytecode
  caches.

## Validation

- Focused script and analyzer tests pass.
- Taption and Taption Tests generic iOS builds pass.
- Connected iPad: Taption and Taption Tests `01.01.24 (156)` installed.
- Focused app tests: 31/31 passed on the connected iPad.
- Cut-boundary real-touch test: 1/1 passed; app evidence records a real hit and
  model commit from frame 118 to 94, followed by an empty-ruler long press.
- Project-open real-touch test: 1/1 passed in isolation; lifecycle attachments
  cover setup, pre-launch, post-launch, and editor-ready, and playback advances
  from frame 6 to 87.
- Auto Caption preparation-progress logic is unit-tested; final visual feel
  remains a separate connected-iPad observation gate.
