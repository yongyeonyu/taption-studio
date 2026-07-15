# RELEASE v01.02.57

Release app version: `01.02.57`
Document version: `01.02.57-ios`
App build number: `289`

Status: `DEVICE_VALIDATION_FAILED` / `DO_NOT_MERGE` / `NOT_UPLOADED`

## Changes

- Requests destruction of every connected scene session on Home Exit and
  removes forced process termination.
- Aligns the project browser with the shared dark/cyan popup chrome while
  preserving existing project-row and Cancel accessibility contracts.
- Attempts to suppress the floating time/frame and subtitle-preview widget row
  while the Canvas settings popover is open.

## Validation

- Rebased onto `044709fec` without a source conflict; the fixed-center playhead
  behavior and the phase1 suppression gate both compile.
- Generic app+test compilation and generic Release PASS.
- Connected-iPad focused unit tests `18/18 PASS`.
- V2 connected-iPhone UI `1/1 PASS`.
- S connected-iPhone UI FAIL: Exit did not move the app out of the foreground.
- O2 connected-iPhone visual FAIL: floating playhead widgets remained visible
  above the open Canvas settings panel.
- Connected-iPad UI tests did not start because Xcode timed out while enabling
  automation mode; this is recorded as infrastructure-blocked, not a product
  test failure.
- No TestFlight upload is claimed.
