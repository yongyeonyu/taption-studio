# NLE C25 Simulator UI/UX Drift Guard Checkpoint

Date: 2026-06-26

## Purpose

Run simulator UI smoke tests that protect the `v01.00.15` interaction contract
not covered by C22 owner tests:

- subtitle end-arrow snap interaction
- attached-boundary diamond snap interaction
- landscape edit-mode keyboard retention
- inline edit playback live text input owner stability across subtitle
  boundaries

## Fixture Fix

The first C25 run failed only on
`PlayheadSnapInteractionUITests/testDragEndDiamondToCenteredPlayheadKeepsSnapTouchingTail`.
The failure was `Missing end diamond handle`.

Root cause: the shared bench SRT fixture has separated subtitles at `00:00`,
`00:30`, and `01:00`. Diamond handles are intentionally shown only for attached
subtitle boundaries, so that fixture cannot produce `handle.diamond.end`.

Test-only fix:

- `ios/TaptionUITests/PlayheadSnapInteractionUITests.swift`
  now writes a small attached-boundary SRT fixture for the diamond smoke only.
- The arrow smoke keeps the wider bench fixture.
- No production UI, gesture, render, or timing code changed.

## Validation

Initial failed guard:

- log: `ios/Reports/Logs/nle-c25-11inch-ui-ux-drift-guard.log`
- result: failed because the diamond smoke expected a handle that cannot exist
  in the old fixture.

Focused rerun after fixture fix:

- `ios/Reports/Logs/nle-c25-11inch-diamond-fixed.log`
- result bundle: `/tmp/taption-nle-c25-diamond-rerun-fixed.xcresult`
- result: passed

Full C25 UI/UX drift guard after fixture fix:

- 11-inch:
  - log: `ios/Reports/Logs/nle-c25-11inch-ui-ux-drift-guard-fixed.log`
  - result bundle: `/tmp/taption-nle-c25-ui-ux-drift-guard-fixed.xcresult`
  - result: passed
- 13-inch:
  - log: `ios/Reports/Logs/nle-c25-13inch-ui-ux-drift-guard.log`
  - result bundle: `/tmp/taption-nle-c25-ui-ux-drift-guard-13.xcresult`
  - result: passed

Generated screenshots:

- `ios/Reports/Snapshots/playhead_tail_interaction_verify_latest.png`
- `ios/Reports/Snapshots/playhead_tail_diamond_interaction_verify_latest.png`

## Still Open

This is simulator proof only. It does not replace real iPad evidence for:

- 120Hz display cadence and observer cadence separation
- CPU p95/frame-drop improvement
- playhead tail or subtitle top-border blur/jitter
- keyboard/focus behavior on physical hardware

## Verdict

C25 closes the simulator UI/UX drift guard for these four smoke scenarios on
11-inch and 13-inch iPad simulator destinations. Real-device proof remains open.
