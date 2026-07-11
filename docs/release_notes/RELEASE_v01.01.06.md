# RELEASE v01.01.06

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_06
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.05`
Release app version: `01.01.06`
Document version: `01.01.06-ios`
App build number: `138`

## Summary

This owner-validation build installs the corrected 50% timeline detent and
bundles the current editor and device-test infrastructure wave.

## Changes

- Two-finger subtitle and clip slicing now maps its visual detent to the live
  band midpoint instead of the earlier fixed-distance position.
- Re-adding the same media creates independent subtitle lineages, while clips
  produced by splitting the same instance continue to share lineage.
- Loading video starts waveform extraction only; automatic VAD and cut-boundary
  analysis are removed from user media-attach paths.
- Taption Tests accepts file-based plan requests and mirrors run evidence into
  `Documents/TaptionTests/Runs/<run_id>/` with manifest identity and MD5 data.
- Cut-boundary ghost dragging, edit-mode highlight handoff, and the selection
  bean redesign from the preceding validation wave remain included.

## Validation

- KPD-158 through KPD-160 focused suites passed 134/134.
- KPD-157 run-store suites passed 24/24.
- KPD-153 plan-request suites passed 23/23.
- Pre-wave full serial suite passed 2425/2425 across 208 suites.
- Current-tip generic iOS build passed.

Physical detent feel, automatic-analysis absence, lineage behavior, plan-file
consumption, and run-store artifact pull remain connected-iPad behavior gates.
