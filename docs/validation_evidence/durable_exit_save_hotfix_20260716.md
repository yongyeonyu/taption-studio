# Durable Exit save hotfix — 2026-07-16

## Reported behavior

On the connected iPad running `01.02.70 (302)`, an explicit Save succeeded,
then a later subtitle overwrite was applied. Exit wrote only
`subtitle_autosave_backup_saved` with `reason=exit_session`; it did not emit a
durable `fcpxml_project_saved` before `editor_session_exited`. Reopening then
loaded the older durable FCPXML. The direct Save event and project mtimes rule
out a tap or disk-write failure.

## Fix

`handleExitRequest` now routes dirty video projects through an async native
FCPXML save and clears the editor only after that save succeeds. A failed Exit
save logs `editor_session_exit_save_failed` and leaves the editor state intact.
Repeated Exit taps coalesce while the save is pending. Clean sessions and Home
Exit retain their existing synchronous routing.

## Validation

- `01.02.71 (303)` version validation: PASS.
- `git diff --check`: PASS.
- M5 simulator focused Exit/save suite: `4/4 PASS`.
- Connected iPad focused Exit/save suite: `2/2 PASS`.
- Generic iOS build-for-testing: PASS.
- Connected iPad `01.02.71 (303)` Debug install, launch and app readback: PASS.
- Pre-install project directory backup copied from the iPad: PASS.
- TestFlight upload was not requested or performed.

The physical focused suite validates the save ordering and failure gate on the
device runtime. Owner-visible touch/reopen confirmation remains a separate UX
gate from build/install proof.
