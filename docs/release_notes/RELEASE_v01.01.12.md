# RELEASE v01.01.12

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_12
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.11`
Release app version: `01.01.12`
Document version: `01.01.12-ios`
App build number: `144`

## Summary

This owner-validation build removes false duplicate-snapshot failures when the
internal Test Console covers the editor during an in-app workflow.

## Changes

- Editor-state snapshots explicitly record `skipped_console_surface` instead of
  writing identical console-covered PNGs.
- Front-surface editor capture remains fail-closed and adds a short render settle
  before mutation-state snapshots.
- The analyzer accepts only the narrow console-surface skip token; other non-ok
  snapshot outcomes remain failures.

## Validation

- Analyzer tests passed 58/58 and editor snapshot skip tests passed 3/3.
- Current-tip generic iOS build passed.
- Device installation and `editor_workflow` verdict are recorded separately for
  this build.
