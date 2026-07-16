# RELEASE v01.02.86

Release app version: `01.02.86`
Document version: `01.02.86-ios`
App build number: `318`

Status: `SPLASH_AND_LOW_ZOOM_CANDIDATE` / `NOT_UPLOADED`

## Changes (owner items 10-12, on top of the 01.02.85 nine-item batch)

- Launch splash (LumaFusion-style): the app icon's three capsule bars fly in
  from the top-left one after another into their staircase slots, then
  "Taption Studio" fades in, then the splash fades out. Background is the
  phase6 default color book's warm graphite base (#1B1A18). Skipped in
  preview mode so UI automation is never blocked.
- Low-zoom subtitle segments: restores AISS behavior — real segment blocks
  render at every zoom. The phase2 low-zoom suppression (and its density
  strip, which only mounted while blocks were hidden) is now default-off;
  AISS_NLE_HIDE_LOW_ZOOM_BLOCKS=1 remains the opt-in escape hatch. Known
  accepted tradeoff: the low-zoom input jank the suppression had removed.
- XCUITest host setup: adds ios/Scripts/setup_xcuitest_passwordless_sudo.sh —
  a one-time, owner-run sudoers drop-in so Xcode's automatic post-failure
  `devicectl diagnose` privilege probe (`sudo -- /usr/bin/true`) never blocks
  a device run on a password prompt. No app-code change.
