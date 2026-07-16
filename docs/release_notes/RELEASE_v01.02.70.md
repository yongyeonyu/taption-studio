# RELEASE v01.02.70

Release app version: `01.02.70`
Document version: `01.02.70-ios`
App build number: `302`

Status: `DEVICE_VALIDATED_PHASE1_CANDIDATE` / `NOT_UPLOADED`

## Changes

- Cleans every secondary iPad scene session, including hidden, disconnected,
  background and foreground-inactive sessions, through public scene APIs.
- Activates and destroys secondary sessions sequentially, then restores the
  retained hosting session to the foreground instead of leaving the app on the
  system Home screen.
- Enables the declared iPad multiwindow surface and all iPad orientations while
  preserving the existing iPhone orientation contract.
- Adds a DEBUG-only focused UI harness that creates a real secondary window and
  verifies the two-session cleanup and single app-switcher-card contract.

## Validation

- `git diff --check`: PASS.
- Focused simulator multiscene Exit UI test: `1/1 PASS`.
- AppExit plus Pad/Phone orientation focused unit tests: `14/14 PASS`.
- Generic iOS build-for-testing: PASS.
- Connected-iPad install/readback: `01.02.70 (302)` PASS.
- Connected-iPad physical multiscene Exit UI test: `1/1 PASS`; two open
  sessions reduced to one, the retained app returned foreground, the hidden
  windows pill was absent and SpringBoard exposed exactly one Taption card.
- The retained-home screenshot was exported from the physical xcresult and
  directly reviewed on the Mac. This is automated physical behavior and visual
  artifact proof, not an owner manual touch session.
- TestFlight upload was not requested and was not performed.
