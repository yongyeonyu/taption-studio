# RELEASE v01.03.33

Release app version: `01.03.33`
Document version: `01.03.33-ios`
App build number: `365`

Status: `PENCIL_ENTRY_FOCUS_PRECEDENCE` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- The active subtitle-editor session now takes precedence over a stale
  timeline focus flag during pencil entry.
- Pressing the pencil no longer waits for a later timeline drag to clear that
  transient flag before the subtitle row can acquire first responder.
- Playback, explicit keyboard hide, and an actual timeline editing session
  continue to suppress subtitle-editor row focus.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.33`)
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v365-version-pin-20260719.xcresult`
- Focused pencil-entry and keyboard-hide tests: **5/5 PASS**, xcresult:
  `ios/Reports/Tests/pencil-entry-focus-v364-second-fix-rerun-20260719.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/pencil-entry-focus-v364-second-fix-generic-build.log`
- Connected iPad device build/install/launch: PASS:
  `ios/Reports/Logs/v365-device-build.log`,
  `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.33 (365)`:
  `ios/Reports/Logs/v365-device-readback.log`
