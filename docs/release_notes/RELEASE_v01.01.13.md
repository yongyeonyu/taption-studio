# RELEASE v01.01.13

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_13
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.12`
Release app version: `01.01.13`
Document version: `01.01.13-ios`
App build number: `145`

## Summary

This owner-validation build repairs Photos-album project media identity persistence
and uses the primary video's display name when saving projects.

## Changes

- Photos local identifiers are encoded in a case-preserving `ph:///` URL path so
  saved multi-clip projects can resolve their assets after relaunch.
- Project import, field mapping, healing, and primary-media persistence use the
  same case-preserving identifier contract.
- Album-backed projects use the captured media display name instead of a `ph://`
  identifier or clip-count label when choosing the saved project name.
- This build also includes the verified timeline common-path relocation and
  left-to-right progress text-fill UI from KPD-193/194.

## Validation

- Photos identifier and saved-project-name focused simulator tests passed 4/4.
- Current-tip generic iOS build passed before the version-only update.
- Device installation and album-project save/relaunch behavior are recorded
  separately for this build.
