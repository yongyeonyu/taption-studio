# RELEASE v01.02.36

Release app version: `01.02.36`
Document version: `01.02.36-ios`
App build number: `268`

## Changes

- Makes the red/green playhead slice controls share one center, adds symmetric
  0.5-second split and center catches, and prevents a returned-to-center gesture
  from committing an earlier action.
- Restores direct clip-edge trim handles and synchronizes only a subtitle that
  touches the edited clip boundary, deleting that subtitle if the new clip span
  can no longer contain it.
- Allows analysis-derived adjacent clip pieces to join, preserves the playhead
  across clip undo/redo, and adds dedicated regular-subtitle merge undo/redo
  coverage.
- Simplifies timeline visuals, retains only the playhead clip's yellow waveform,
  removes the playhead pill and outer track borders, and keeps subtitle text
  visible with filename-style truncation at wide zoom.
- Adds red/yellow project markers with memo editing and long-press deletion,
  persists the last editor position/selection/zoom/viewport in the project, and
  hardens external-keyboard navigation and explicit keyboard hiding.
- Unifies text-action control metrics and refreshes keyboard/help copy while
  retaining the R1/R5 and D1 v1-v3 timeline performance changes.

## Validation

- Focused simulator policy, model, undo, keyboard, marker, workspace, timeline
  splice and indexing regressions: `286/286 PASS`.
- `git diff --check`, generic Debug and generic Release builds PASS before the
  connected-device checkpoint.
- Connected-iPad UX, performance A/B, archive and TestFlight delivery are
  pending this release note's final update.
