# RELEASE v01.02.56

Release app version: `01.02.56`
Document version: `01.02.56-ios`
App build number: `288`

## Changes

- Stops the read-only fit-to-view subtitle track from dismissing an editor that
  is already in normal mode whenever the track view appears or re-evaluates its
  editing availability.
- Preserves editing dismissal when an actual subtitle text/keyboard context is
  active and the timeline crosses below the editable zoom threshold.
- Retains cancellation of selection-move, boundary-drag, segment-move and popup
  previews on a read-only timeline.

## Validation

- `git diff --check` PASS.
- Connected-iPad focused `TimelineZoomStateTests`: `19/19 PASS`, failures `0`,
  skipped `0`.
- Generic app+test compilation, generic Release, connected-iPad install/launch
  and current-device runtime log verification are recorded in
  `docs/validation_evidence/read_only_timeline_dismiss_loop_20260715.md`.
- Connected-iPad fit-to-view fixture session
  `5007154D-6502-4C80-8A6A-471FF5156373` kept content width at `1366`, with
  normal-mode dismiss requests `0` and responder resigns `0`. Its unrelated
  shared `edit_mode_probe` failure is not counted as a target failure or a full
  basic-feature PASS.
- No TestFlight upload is claimed.
