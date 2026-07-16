# RELEASE v01.02.63

Release app version: `01.02.63`
Document version: `01.02.63-ios`
App build number: `295`

Status: `DEVICE_O2_PASS` / `PENDING_MERGE_GATE` / `NOT_UPLOADED`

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
- Connected iPad Pro 12.9-inch (6th generation) O2 focused UI test:
  `1/1 PASS`, failures/skips `0/0`. The physical test taps `Apply All`, verifies
  panel dismissal, and verifies restoration of the time/frame and
  subtitle-preview widgets.
- Physical attachment review confirms the pinned `Apply All` action is visible
  inside the open canvas-settings panel.
- Installed-app readback: `Taption 01.02.63 (295)` Debug.
- Build/install, physical automated behavior, owner manual visual UX, and
  TestFlight state remain separate proof surfaces. Manual UX and TestFlight
  upload are not claimed.
