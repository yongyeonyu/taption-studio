# Taption 01.06.40 (672)

- Release app version: `01.06.40`
- Document version: `01.06.40-ios`
- App build number: `672`

The owner's morning decisions, all of them, plus the save-on-exit work.

## Shuttle, final form

- The ladder is 1 through 4 in half-speed steps, reverse mirrored; the
  sub-1x bands are gone and the ceiling is four.
- Audio plays across the whole ladder — the cutoff derives from the
  ladder's own ceiling, so the two can never drift apart. Reverse stays
  silent by approval; the platform renders no audio at negative rate.
- The shuttle follows the direction-inversion setting through the same
  function panning and precise scrub use.
- The ellipse keeps the circle's width and flattens instead of widening;
  the square drops a point. A mode reshapes the knob, never grows it.

## Leaving for home saves everything

Exiting the editor now runs the same save the button runs — the autosave
gates deliberately ignored playhead moves, which is why the thumbnail
only changed on explicit save. A small poster of the exit frame is baked
beside the sidecar, so the row shows the edit point even after a force
quit removes the restored media. Resolution is instrumented; the silence
that made this defect unloggable is gone.

## Evidence status

- Prove install and bundle readback as `01.06.40 (672)` separately from tests.
- On a physical iPad, verify the seven-step 1×–4× shuttle ladder, forward audio,
  reverse silence, direction inversion, seven detents, 180 pt maximum reach,
  knob shape and post-shuttle idle CPU.
- Exit an edited project through Home, then verify durable subtitle/project save,
  the recent-project poster, and force-quit reopen behavior.
- Run the release-note and `handoff/pending-tests.md` selectors with exact
  parenthesized names and report same-run xcresult counts. Any unexecuted visual,
  audio, keyboard or touch gate remains `전제미충족`, not PASS.

## Not in this build

Open editor defects remain in `docs/planning_queue/ACTION_ITEMS.md`; they are
not claims of this candidate.
