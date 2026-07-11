# RELEASE v01.01.05

Release date: 2026-07-11
Phase: IOS_EDITOR_VALIDATION_V01_01_05
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.01.04`
Release app version: `01.01.05`
Document version: `01.01.05-ios`
App build number: `137`

## Summary

This owner-validation patch adds KPD-143's playhead cut-boundary arrows while
retaining KPD-142's single yellow clip-highlight rule.

## Changes

- A paused playhead within the cut proximity threshold shows boundary arrows.
- Tapping the arrows arms the selected boundary; dragging previews and commits
  a frame-quantized boundary move through the existing cut-boundary model path.
- Arm state clears on commit, retap, seeking, or playback.
- `AISS_PLAYHEAD_CUT_BOUNDARY_ARROWS=0` remains the immediate kill switch.

## Validation

- New arrow policy and ruler-handle policy suites passed 27/27.
- Existing cut-boundary ContentViewModel regression tests passed 3/3 serially.
- Generic iOS build passed.
- Version validation and the version checkpoint passed 1/1.
- Connected owner-iPad build/install/launch passed; `devicectl` confirms
  `com.taption.app` version `01.01.05`, build `137`.
- Device gesture logs and visual proof remain pending because the delivered
  automation has no deterministic cut-candidate plus nearby-playhead fixture.
