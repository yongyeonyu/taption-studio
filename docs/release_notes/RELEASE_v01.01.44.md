# RELEASE v01.01.44

Release date: 2026-07-12
Phase: REJECTED_DEVICE_BEHAVIOR
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected predecessor: `v01.01.43 (175)`
Release app version: `01.01.44`
Document version: `01.01.44-ios`
App build number: `176`

## Summary

This release wires drag-edge auto-scroll into selected NLE clip trim gestures,
including fixed-center playhead navigation and consumed-delta feedback into the
trim ghost/commit. It also gives trim drag priority over the adjacent clip
button while keeping merge long-press simultaneous and guarded.

## Validation

- `git diff --check`: PASS.
- generic iOS app build: PASS.
- generic build-for-testing: PASS.
- connected-iPad focused trim XCUITest: gesture/model commit PASS, but no
  `timeline_drag_edge_auto_scroll_tick` was emitted during the one-second edge
  hold. Build `177` adds active-on-appear clock startup and supersedes this build.
