# RELEASE v01.02.69

Release app version: `01.02.69`
Document version: `01.02.69-ios`
App build number: `301`

Status: `PHASE1_IPAD_MULTISCENE_DIAGNOSTIC` / `NOT_UPLOADED`

## Changes

- Makes the declared iPad multiwindow surface usable by dropping the
  full-screen-only requirement and supporting every iPad orientation while
  preserving the existing iPhone orientation mask.
- Extends Exit cleanup from currently connected scenes to every open scene
  session. A hidden/disconnected secondary is reactivated through public API,
  then destroyed after it becomes foreground-active; the hosting scene stays.
- Adds a DEBUG-only focused UI harness that creates a real secondary window and
  proves the open-session and app-switcher cleanup contract.

## Validation

- `git diff --check`: PASS.
- Focused simulator multiscene Exit UI test: `1/1 PASS`.
- AppExit and Pad/Phone orientation focused unit tests: `14/14 PASS`.
- Connected-iPad build/install/readback: PASS. The first physical UI run
  materialized two connected sessions (`c2,o2`) but stopped at a simulator-only
  precondition before tapping Exit; this is diagnostic evidence, not closure.
- TestFlight upload was not requested and was not performed.
