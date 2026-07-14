# RELEASE v01.02.37

Release app version: `01.02.37`
Document version: `01.02.37-ios`
App build number: `269`

## Changes

- Makes the red/green playhead slice controls share one center, adds symmetric
  0.5-second split and center catches, and prevents a returned-to-center gesture
  from committing an earlier action.
- Restores direct clip-edge trim handles and synchronizes only the subtitle
  touching the edited clip boundary, deleting it if the shortened clip can no
  longer contain it. Clip undo/redo preserves the current playhead.
- Allows analysis-derived adjacent clip pieces to join and simplifies the
  timeline: no playhead pill, analysis boundary pins, playhead boundary arrows,
  selected-clip tint/border, or outer subtitle/waveform boxes. Only the clip
  under the playhead uses a yellow waveform.
- Keeps subtitle text visible at wide zoom with filename-style clipping, adds
  red/yellow user markers with memo editing and long-press deletion, and stores
  marker memos plus the last editor selection/playhead/zoom/viewport in the
  canonical project asset.
- Prevents `<< / >>` navigation from replacing the software-keyboard responder,
  makes explicit keyboard hide persistent until a direct edit, adds intuitive
  keyboard emoji help, and standardizes text-action metrics.
- Retains the R1/R5 cold-rebuild reductions and D1 v1-v3 timeline-cache splice
  behavior.

## Validation

- Focused gesture, model, undo, keyboard, marker, workspace, timeline splice
  and indexing regressions: `286/286 PASS`.
- Canonical marker asset writer round-trip `4/4 PASS`; real FCPXML model-open
  marker memo restore `1/1 PASS`.
- `git diff --check`, generic Debug and generic Release builds PASS.
- Connected-iPad 30-minute / 1,000-subtitle / 300-clip warm repeat:
  forced-cold p95 `11.727 ms` versus retained `12.090 ms`; maximum refresh
  `120Hz`; zoom failures `0`; D1 supported rebuilds `0/0/0/0`, intended fallback
  `1`.
- Connected-iPad `01.02.37 (269)` Debug build/install/launch/readback PASS.
  Physical feel/keyboard/marker reopen and TestFlight delivery remain pending
  this note's final update.
