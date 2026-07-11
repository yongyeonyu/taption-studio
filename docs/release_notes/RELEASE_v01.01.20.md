# RELEASE v01.01.20

Release date: 2026-07-12
Phase: IOS_TEST_CONSOLE_TARGET_V01_01_20
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.19`
Release app version: `01.01.20`
Document version: `01.01.20-ios`
App build number: `152`

## Summary

This internal validation build adds a separately signed Taption Tests console
app while retaining the main Taption app and ephemeral XCUITest lane.

## Changes

- Added the `Taption Tests` app target with bundle identifier
  `com.taption.tests`.
- Shared the existing Taption sources and package dependencies while excluding
  the main app entry point.
- Kept the test console app free of iCloud and App Group entitlements.

## Validation

- Version contract and project target listing passed.
- Taption Tests Debug device build, signing, install, and launch passed.
