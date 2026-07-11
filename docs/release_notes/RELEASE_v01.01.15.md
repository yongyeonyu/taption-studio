# RELEASE v01.01.15

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_15
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.14`
Release app version: `01.01.15`
Document version: `01.01.15-ios`
App build number: `147`

## Summary

This owner-validation build bundles a real AV1 fixture so the Test Console AV1
plans can exercise device decoding and cleanup instead of taking the missing-asset
skip path.

## Changes

- Added a deterministic two-second AV1 MP4 under the app's synchronized resource
  group.
- Updated the media-fixture contract test to require AV1 bundle resolution for
  both AV1 test plans.
- Includes KPD-202's richer synthetic visual-cut fixture and honest AV1 fallback.

## Validation

- Device-test analyzer unit tests passed 58/58.
- AV1 media-fixture contract focused XCTest passed.
- Current-tip generic iOS build passed.
