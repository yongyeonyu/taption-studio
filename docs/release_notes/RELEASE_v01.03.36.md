# RELEASE v01.03.36

Release app version: `01.03.36`
Document version: `01.03.36-ios`
App build number: `368`

Status: `KEYBOARD_REARM_CLEANUP` / `FOCUSED_TESTED` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- Removed keyboard-hide notification recovery functions that re-scheduled text
  focus after the software keyboard had already started dismissing.
- Removed their write-only preserved-focus state and the detached-input rebuild
  policy.
- Kept first pencil entry, row/navigation transfer, playback suspension, and
  playback-stop caret restoration as the only editing-session focus routes.
- Added a source regression test that forbids focus preparation or deferred
  focus scheduling inside keyboard will-hide, did-hide, and frame-collapse
  handlers.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.36`).
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v368-version-pin.xcresult`
- Focused keyboard lifecycle tests: **164/164 PASS**, xcresult:
  `ios/Reports/Tests/v368-keyboard-cleanup-focused-rerun.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/v368-generic-build.log`
- Connected iPad build/install/launch: PASS:
  `ios/Reports/Logs/v368-device-build.log`,
  `ios/Reports/Logs/v368-device-install.log`,
  `ios/Reports/Logs/v368-device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.36 (368)`:
  `ios/Reports/Logs/v368-device-readback.log`
