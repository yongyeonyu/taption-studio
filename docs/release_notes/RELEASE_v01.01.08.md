# RELEASE v01.01.08

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_08
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.07`
Release app version: `01.01.08`
Document version: `01.01.08-ios`
App build number: `140`

## Summary

This owner-validation build bundles the latest export, timeline interaction,
project naming, progress visibility, and editor performance work.

## Changes

- Subtitle-only video export uses an alpha-capable MOV path, with orientation,
  mirroring, and transparency guarded by pixel tests.
- Multiclip projects save with the first source filename instead of the
  aggregate `N clips` label.
- Clip trim handles are enabled by default and show a paint-only ghost preview
  while a selected clip boundary is dragged.
- Video analysis displays a determinate progress bar under its bottom-menu
  button; the existing recognition progress presentation remains unchanged.
- Static-surface diagnostic logging coalesces viewport-only churn, and
  superseded multisource composition builds stop before completing throwaway
  work.
- Taption Tests gains owner-free run-store retrieval with integrity and
  zero-execution gates.

## Validation

- KPD-164 through KPD-171 focused suites passed 257/257 in Dex validation.
- Current-tip generic iOS builds passed after each app-code landing.
- Device install, visual behavior, export artifact inspection, and performance
  measurements are recorded separately after installing this build.
