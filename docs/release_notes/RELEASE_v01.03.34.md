# RELEASE v01.03.34

Release app version: `01.03.34`
Document version: `01.03.34-ios`
App build number: `366`

Status: `SOFTWARE_KEYBOARD_DIRECT_PENCIL_ENTRY` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- Pencil entry now commits the subtitle-editor mode before publishing its text
  focus target, preventing the outgoing timeline row from consuming the focus
  request.
- When no external keyboard is connected, one pencil press now enters subtitle
  editing and requests the software keyboard without requiring a follow-up
  drag.
- Subtitle-editor focus recovery now crosses a real render frame between
  clearing and reasserting the target so SwiftUI cannot coalesce the transition.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.34`)
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v366-version-pin-20260719-002313.xcresult`
- Focused pencil-entry tests: **6/6 PASS**, xcresult:
  `ios/Reports/Tests/pencil-direct-software-entry-20260719-001900.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/pencil-direct-software-entry-generic-build.log`
- Connected iPad device build/install/launch: PASS:
  `ios/Reports/Logs/v366-device-build.log`,
  `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.34 (366)`:
  `ios/Reports/Logs/v366-device-readback.log`
