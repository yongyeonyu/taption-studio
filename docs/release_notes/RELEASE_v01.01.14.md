# RELEASE v01.01.14

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_14
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.13`
Release app version: `01.01.14`
Document version: `01.01.14-ios`
App build number: `146`

## Summary

This owner-validation build makes the cut-boundary assertion plan media-independent
and adds deterministic shared media plus fail-closed aggregation for owner-free
Test Console run-all execution.

## Changes

- Cut-boundary move, delete, and add assertions no longer stop at the shared
  staged-media requirement.
- Media-requiring Test Console plans receive a deterministic local MP4 and paired
  subtitle fixture.
- Run-all execution has per-plan time bounds and emits a fail-closed aggregate
  across all 19 catalog plans.
- Failed recognition plans terminate their remaining waits promptly.

## Validation

- Fixture-contract and Test Console model tests passed 28/28.
- Current-tip generic iOS build passed.
- Device cut-boundary and run-all outcomes are recorded separately for this build.
