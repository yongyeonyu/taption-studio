# RELEASE v01.02.71

Release app version: `01.02.71`
Document version: `01.02.71-ios`
App build number: `303`

Status: `DEVICE_VALIDATION_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Makes editor Exit a durable project-save boundary for dirty video projects.
- Waits for the native FCPXML project and sidecars to finish saving before the
  editor session is cleared and Home is shown.
- Keeps the editor open when the Exit save fails instead of discarding the
  current in-memory changes.
- Coalesces repeated Exit requests while the durable save is in progress.

## Validation

- Current iPad `01.02.70 (302)` diagnostics confirmed the reported sequence:
  an explicit Save succeeded, a later subtitle overwrite was applied, and Exit
  wrote only a recovery backup before reopening the older durable FCPXML.
- `git diff --check`: PASS.
- Focused simulator save-before-exit and failure-keeps-editor-open tests plus
  existing Exit routing tests: `4/4 PASS`.
- Generic iOS build and connected-iPad install/runtime proof: pending.
- TestFlight upload was not requested and was not performed.
