# RELEASE v01.02.71

Release app version: `01.02.71`
Document version: `01.02.71-ios`
App build number: `303`

Status: `PHASE2_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Makes editor Exit a durable project-save boundary for dirty video projects.
- Waits for the native FCPXML project and sidecars to finish saving before the
  editor session is cleared and Home is shown.
- Keeps the editor open when the Exit save fails instead of discarding the
  current in-memory changes.
- Coalesces repeated Exit requests while the durable save is in progress.

- Rebased the complete phase2 candidate onto the validated phase1 `main`.
- Preserved the phase1 near-black project browser while adding project-card
  rename, duplicate and confirmed-delete actions with data-integrity coverage.
- Added marker navigation, row time-label controls, ripple timing, automatic
  canvas resolution, center snapping, low-zoom subtitle density, playhead-knob
  actions and serial durable autosave coalescing.
- Preserved fixed-center playhead ownership and canvas-popover widget suppression
  across the phase1/phase2 conflict resolution.

## Validation

- Current iPad `01.02.70 (302)` diagnostics confirmed the reported sequence:
  an explicit Save succeeded, a later subtitle overwrite was applied, and Exit
  wrote only a recovery backup before reopening the older durable FCPXML.
- `git diff --check`: PASS.
- Focused simulator save-before-exit and failure-keeps-editor-open tests plus
  existing Exit routing tests: `4/4 PASS`.
- Generic iOS build and connected-iPad install/runtime proof: pending.
- Rebased focused simulator phase2 suite: `117/117 PASS` before the version-only
  bump. Generic iOS app+test build and connected-device behavior proof remain
  separate gates.
- TestFlight upload was not requested and was not performed.
