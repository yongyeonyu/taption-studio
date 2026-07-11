# RELEASE v01.01.45

Release date: 2026-07-12
Phase: REJECTED_DEVICE_BEHAVIOR
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected predecessors: `v01.01.43 (175)`, `v01.01.44 (176)`
Release app version: `01.01.45`
Document version: `01.01.45-ios`
App build number: `177`

## Summary

This release keeps the selected-clip trim edge auto-scroll wiring from build
176 and makes its display-link lifecycle robust when SwiftUI presents the
modifier already active after fixed-center clip navigation.

## Validation

- `git diff --check`: pending.
- generic iOS app build: pending.
- generic build-for-testing: pending.
- connected-iPad focused policy/state/clock unit tests: PASS.
- connected-iPad trim XCUITest: gesture/model commit PASS, but still no
  auto-scroll tick. Build `178` adds probe-only lifecycle/tick diagnostics to
  distinguish activation, configuration, clock delivery, and velocity.
