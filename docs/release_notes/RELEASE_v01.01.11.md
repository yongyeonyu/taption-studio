# RELEASE v01.01.11

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_11
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.10`
Release app version: `01.01.11`
Document version: `01.01.11-ios`
App build number: `143`

## Summary

This owner-validation build adds the single-app Test Console run-all path and
three additional deterministic Help screenshot scenarios.

## Changes

- `TAPTION_TEST_CONSOLE_AUTORUN=all` opens the real internal Test Console and
  sequentially drives all 15 in-app plans without owner taps.
- Run-all completion publishes a deterministic
  `test.console.autorun.completed.all` marker and automation row.
- Fine scrub, subtitle background styling, and video export Help states now use
  launch-reproducible force-state seams.

## Validation

- `TestConsoleAutorunSeamTests` passed 16/16 with zero failures or skips.
- Generic build, device installation, run-all execution, and unified run-store
  retrieval are recorded separately for this build.
