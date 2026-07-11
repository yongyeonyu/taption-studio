# RELEASE v01.01.17

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_17
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.16`
Release app version: `01.01.17`
Document version: `01.01.17-ios`
App build number: `149`

## Summary

This owner-validation build separates VAD progress from video-analysis progress
and closes the two AV1 device-test failures found on build 148.

## Changes

- VAD speech-region loading no longer activates the video-analysis indicator.
- Late AV1 progress callbacks are ignored after cancellation.
- The AV1 test route removes its redundant production output alias after
  preserving the canonical proof artifact.

## Validation

- Focused AV1 cancellation and bottom-menu presentation tests passed 12/12.
- Current-tip generic iOS build passed.
