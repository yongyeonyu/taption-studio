# RELEASE v01.01.16

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_16
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.15`
Release app version: `01.01.16`
Document version: `01.01.16-ios`
App build number: `148`

## Summary

This owner-validation build accelerates large FCPXML project parsing and advances
the owner-free Test Console toward all-green execution with real speech media.

## Changes

- Reuses precompiled FCPXML attribute expressions during project import.
- Emits verifier-counted completion rows for assertion plans.
- Adds audio to generated fallback media and suppresses covered editor snapshots
  across five plans.
- Bundles a deterministic H.264/AAC spoken sample with three visual-cut segments
  for recognition and video-analysis device plans.

## Validation

- Run-store and zero-execution Python tests passed 56/56.
- Focused FCPXML, fixture-contract, and Test Console model tests passed 35/35.
- Current-tip generic iOS build passed.
