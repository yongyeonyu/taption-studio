# RELEASE v01.01.48

Release date: 2026-07-12
Phase: DIAGNOSTIC_INCONCLUSIVE
Base branch: `main`
Immediately previous validated release: `v01.01.42`
Rejected/diagnostic predecessors: `v01.01.43 (175)` through `v01.01.47 (179)`
Release app version: `01.01.48`
Document version: `01.01.48-ios`
App build number: `180`

## Summary

This diagnostic release records direct trim-session entry and raw display-link
callback delivery before edge velocity and consumption are evaluated.

## Validation

- version, diff, generic build: pending.
- connected-iPad trim gesture/model commit: PASS.
- direct probe records were not emitted in this XCUITest launch, so build `181`
  adds an environment-independent immediate edge tick and raises the UI
  acceptance threshold above the raw 12-point drag contribution.
