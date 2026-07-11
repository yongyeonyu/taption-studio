# RELEASE v01.01.46

Release date: 2026-07-12
Phase: DIAGNOSTIC_COMPLETE_REJECTED
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected predecessors: `v01.01.43 (175)` through `v01.01.45 (177)`
Release app version: `01.01.46`
Document version: `01.01.46-ios`
App build number: `178`

## Summary

This diagnostic release retains the clip trim edge-auto-scroll implementation
and records probe-only modifier lifecycle, display-link tick, coordinate, and
velocity evidence when the dedicated XCUITest environment flag is enabled.

## Validation

- version and `git diff --check`: pending.
- generic iOS app/build-for-testing: pending.
- connected-iPad trim XCUITest and model commit: PASS.
- probe result: the modifier repeatedly appeared/configured with `active=false`;
  no active transition occurred during the gesture. Build `179` moves clock
  configure/start directly into the trim gesture and accumulates frame state in
  a reference session independent of SwiftUI body invalidation.
