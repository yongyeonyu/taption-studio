# RELEASE v01.01.04

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_04
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.03`
Release app version: `01.01.04`
Document version: `01.01.04-ios`
App build number: `136`

## Summary

This owner-validation patch advances the connected-iPad install checkpoint by
one patch and build number. It includes KPD-142's single yellow clip-highlight
rule.

## Changes

- When a clip is explicitly selected, only that clip receives the yellow
  stroke. The playhead-synced yellow stroke is suppressed until no clip is
  selected, preventing two simultaneous yellow clip boxes during a drag.

## Validation

- `NLEClipStripTimelineLayoutTests` plus the version checkpoint passed 34/34.
- Version validation passed for `01.01.04`.
- Connected owner-iPad build/install/launch passed; `devicectl` confirms
  `com.taption.app` version `01.01.04`, build `136`.
- The physical selected-clip drag visual check remains an owner confirmation.
