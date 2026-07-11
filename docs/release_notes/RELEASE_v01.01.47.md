# RELEASE v01.01.47

Release date: 2026-07-12
Phase: DIAGNOSTIC_INCOMPLETE
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected predecessors: `v01.01.43 (175)` through `v01.01.46 (178)`
Release app version: `01.01.47`
Document version: `01.01.47-ios`
App build number: `179`

## Summary

This release starts selected-clip trim edge auto-scroll directly from the trim
gesture instead of waiting for a SwiftUI render-state transition. A reference
session keeps the live screen X and cumulative fixed-center frame while the
finger is held at the edge, then finalizes the seek on release.

## Validation

- version and `git diff --check`: pending.
- generic iOS app/build-for-testing: pending.
- connected-iPad trim gesture/model commit: PASS.
- consumed tick: not observed. Build `180` distinguishes direct-session entry
  from display-link callback delivery before the velocity/consumption guard.
