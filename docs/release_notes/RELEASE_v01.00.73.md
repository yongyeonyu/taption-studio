# RELEASE v01.00.73

Release date: 2026-07-11
Phase: IOS_EDITOR_RELEASE_V01_00_73
Base branch: `claude/editor-bugs-timeline-perf-ifkqbf`
Immediately previous release: `v01.00.72`
Release app version: `01.00.73`
Document version: `01.00.73-ios`
App build number: `130`

## Summary

v01.00.73 packages the KPD-087~090 editor updates and the comprehensive
device-validation automation/reporting workflow.

## Changes

- KPD-087: Text Focus LOD returns to default OFF after the device regression;
  Low Zoom LOD remains default ON and the device runner now preserves unset
  tri-state flag values.
- KPD-088: spatial frame-difference and 2D edge signals improve cut detection
  for same-profile hard cuts.
- KPD-089: video-analysis popup UX is normalized across VAD and cut-analysis
  tabs, with stable controls and sizing.
- KPD-090: FCPXML export splits subtitles that cross multiclip cut boundaries.
- Comprehensive validation now includes video-analysis beta analysis,
  storage-audit parsing, and explicit simulator/physical proof boundaries.

## Validation

- Focused automation suite: 24/24 PASS.
- `git diff --check` and shell/Python syntax validation passed.
- Full simulator XCUITest execution remains blocked by the Xcode simulator
  app-launch/quiescence hang documented in `docs/handoff/DEX_handoff.md` DEX-106.
- Connected iPad installation is pending device availability; the iPad was
  listed Offline at release preparation time.
