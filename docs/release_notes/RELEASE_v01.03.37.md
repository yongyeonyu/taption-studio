# RELEASE v01.03.37

Release app version: `01.03.37`
Document version: `01.03.37-ios`
App build number: `369`

Status: `KEYBOARD_DEAD_ROUTE_CLEANUP` / `FOCUSED_TESTED` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- Removed the unused previous/next subtitle navigation functions superseded by
  the common vertical-navigation route.
- Removed the unreferenced queued-vertical-navigation state, callback, logging,
  and tests. No production code ever submitted a queued target.
- Removed the unused retention-field unregister function; the stored reference
  is weak and clears automatically when the representable is dismantled.
- Kept the deliberate keyboard routes: pencil entry, explicit user hide,
  row/segment focus transfer, playback suspension, and playback-stop caret
  restoration.
- Added a source regression test that rejects reintroduction of the dead
  navigation symbols.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.37`).
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v369-version-pin-20260718T175513Z.xcresult`
- Focused keyboard lifecycle tests: **8/8 PASS**, xcresult:
  `ios/Reports/Tests/v368-keyboard-dead-route-cleanup-focused-20260718T175128Z.xcresult`
- Dead-route source regression: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v368-keyboard-dead-route-source-20260718T175307Z.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/v369-generic-build.log`
- Connected iPad build/install/launch: PASS:
  `ios/Reports/Logs/v369-device-build.log`,
  `ios/Reports/Logs/v369-device-install.log`,
  `ios/Reports/Logs/v369-device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.37 (369)`:
  `ios/Reports/Logs/v369-device-readback.log`
