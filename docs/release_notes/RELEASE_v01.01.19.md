# RELEASE v01.01.19

Release date: 2026-07-12
Phase: IOS_EDITOR_VALIDATION_V01_01_19
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.18`
Release app version: `01.01.19`
Document version: `01.01.19-ios`
App build number: `151`

## Summary

This owner-validation build hardens the device test lanes and removes the
retained-playhead line from the empty home surface.

## Changes

- Run-all STT, editor-surface, and video-analysis contracts now classify
  environment-dependent states without masking real failures.
- The retained timeline playhead host mounts only when media frames exist.
- Connected-iPad UI tests can run as an explicit real-touch lane.

## Validation

- Python test-lane and analyzer tests passed 29/29.
- Focused render-spine and version tests passed.
- Current-tip generic iOS build passed.
