# RELEASE v01.01.01

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_01
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.00`
Release app version: `01.01.01`
Document version: `01.01.01-ios`
App build number: `133`

## Summary

This validation patch applies the owner rule that every new iPad download uses
a new patch version and build number. It packages the verified KPD-131 clip
navigation behavior and the KPD-133 subtitle recompute unification.

## Changes

- Clip-mode `<<` / `>>` transport navigates between adjacent clips and logs the
  destination clip identifier.
- The clip containing the playhead shows a yellow stroke independently of the
  explicit clip selection fill.
- Clip move and merge-proposal delete recompute subtitle placement and capture
  subtitle state in the same undo snapshot as the clip edit.

## Validation

- KPD-131 `ContentViewModelTests`: 453/453 passed.
- Connected-iPad 11b clip-navigation smoke passed with target clip IDs and a
  valid visual snapshot on build 132.
- KPD-133 trim-sync plus `ContentViewModelTests`: 460/460 passed.
- Version validation passed, and connected-iPad build/install/launch confirmed
  `com.taption.app` version `01.01.01`, bundle/build `133`.
