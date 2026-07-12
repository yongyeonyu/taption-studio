# RELEASE v01.01.62

Release date: 2026-07-12
Phase: DEVICE_MEASUREMENT_INCOMPLETE
Base branch: `codex/photos-project-browser-proof-194`
Immediately previous validated release: `v01.01.61`
Release app version: `01.01.62`
Document version: `01.01.62-ios`
App build number: `194`

## Summary

Extend the Debug/internal project-browser automation fixture to discover
Photos identifiers from existing Taption edit sidecars, resolve a currently
available PhotoKit asset, save it through the production `.aissproj` path and
open it by tapping the real project-browser row.

The hook remains explicit-env, Debug and internal-channel gated. Public release
behavior is unchanged.

## Validation

- version validation and generic iOS build: PASS.
- sidecar discovery policy tests: `3/3` PASS.
- connected-iPad PhotoKit candidate resolution: PASS; one of three stored
  identifiers resolved to a playable asset with `57,447` frames.
- project-browser presentation: BLOCKED by an automation readiness bug that
  required `selectedVideoURL` even for a Photos-backed source. The player and
  frame count were ready, but the fixture timed out after 80 checks.
- fixed and re-versioned in `01.01.63 (195)`; no product reopen verdict is
  claimed from build 194.
