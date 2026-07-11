# RELEASE v01.01.43

Release date: 2026-07-12
Phase: REJECTED_DEVICE_VALIDATION
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Release app version: `01.01.43`
Document version: `01.01.43-ios`
App build number: `175`

## Summary

This release wires the existing drag-edge auto-scroll policy into selected NLE
clip trim gestures. It consumes either viewport offset or fixed-center
playhead-frame movement, feeds the consumed content delta back into the trim
ghost/commit translation, and records requested versus consumed movement for
the selected physical-device probe.

## Validation

- `git diff --check`: PASS.
- generic iOS app build: PASS,
  `ios/Reports/Logs/clip-edge-auto-scroll-generic-build.log`.
- generic build-for-testing: PASS,
  `ios/Reports/Logs/clip-edge-auto-scroll-build-for-testing.log`.
- connected-iPad unit tests: `47/47` PASS.
- installed checkpoint: `01.01.43 (175)`.
- selected XCUITest: REJECTED. It reached the selected clip/handle surface but
  emitted no edge tick, ghost or trim commit; the adjacent clip button won the
  gesture arena. Build `176` moves trim drag to high priority while preserving
  merge long-press as a simultaneous guarded gesture.
