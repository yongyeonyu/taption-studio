# RELEASE v01.02.63

Release app version: `01.02.63`
Document version: `01.02.63-ios`
App build number: `295`

Status: `PENDING_DEVICE_VALIDATION` / `DO_NOT_MERGE_UNTIL_VALIDATED` / `NOT_UPLOADED`

## Changes

- Retains the phase1 V2/O2 candidate, low-zoom interaction fence, and the
  unresolved public-API S boundary.
- Corrects the O2 focused UI test so it taps the pinned `Apply All` action and
  verifies both playhead widgets restore after the callback dismisses the panel.

## Validation

- `git diff --check` and `Scripts/validate_version.sh` PASS.
- iPad Pro 11-inch M5 simulator O2 focused UI test: `1/1 PASS`; the test taps
  the pinned `Apply All` button and verifies panel dismissal plus restoration
  of the time/frame and subtitle-preview widgets.
- The simulator attachment visually shows `Apply All` inside the open panel.
- Connected-iPad execution was attempted twice but stopped before test-body
  execution because automation mode timed out. Installed-app readback remains
  `01.02.62 (294)` Debug; `01.02.63 (295)` was not installed.
- Physical automated behavior, owner visual UX proof, and TestFlight state
  remain separate OPEN gates.
