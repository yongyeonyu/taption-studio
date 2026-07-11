# RELEASE v01.01.07

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_07
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.06`
Release app version: `01.01.07`
Document version: `01.01.07-ios`
App build number: `139`

## Summary

This owner-validation patch installs the completed Help reorganization and
Korean localization pass that landed after build 138.

## Changes

- Help is consolidated into six compact functional categories plus legal
  entries, with gesture and workflow descriptions aligned to current behavior.
- Korean localization coverage is expanded across settings, editor panels,
  subtitle styling, recognition, export, project browsing, and information
  popups.
- Korean terminology consistently uses `파형` and `재생헤드` for waveform and
  playhead.

## Validation

- `HelpContentTests` passed 13/13.
- Current-tip generic iOS build passed with the Help and localization changes.
- KPD-158 through KPD-160 focused suites passed 134/134 in the preceding build.

Connected-iPad visual checks remain required for the six compact Help
categories and representative Korean UI surfaces.
