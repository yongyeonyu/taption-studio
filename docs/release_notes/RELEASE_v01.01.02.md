# RELEASE v01.01.02

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_02
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.01`
Release app version: `01.01.02`
Document version: `01.01.02-ios`
App build number: `134`

## Summary

This validation patch includes the KPD-134 cut-boundary ground-truth analyzer
gate and KPD-135 empty-session ruler visibility fix. It follows the owner rule
that each new iPad download uses a new patch version and build number.

## Changes

- Video-analysis proof can evaluate annotated cut boundaries using FEC, MSC,
  OVER, mean error, maximum error, and a fail-closed 40 ms tolerance gate.
- Empty sessions hide the timeline ruler ticks, baseline, and playhead caret
  while preserving the occupied layout height.

## Validation

- KPD-134 analyzer tests passed 12/12.
- Version validation and the version checkpoint test passed.
- Connected owner-iPad build/install/launch passed; `devicectl` confirms
  `com.taption.app` version `01.01.02`, build `134`.
- A no-reinstall device run recorded the expected KPD-134 marker
  `boundary_ground_truth.status=skipped` with
  `reason=video_id_not_in_ground_truth`. The broader legacy analyzer still
  failed two unrelated assertions, so this is not reported as a full-lane pass.
- KPD-135 is compiled and installed. Its requested empty-session physical
  screenshot remains an owner-visible gate because the current host has no
  direct connected-iPad screenshot command and rerunning UI tests would
  reinstall the same build, contrary to the owner version rule.
