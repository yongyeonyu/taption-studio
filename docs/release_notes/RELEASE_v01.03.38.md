# RELEASE v01.03.38

Release app version: `01.03.38`
Document version: `01.03.38-ios`
App build number: `370`

Status: `KEYBOARD_SINGLE_INPUT_OWNER` / `FOCUSED_TESTED` / `CONNECTED_IPAD_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Removed the remaining unused adjacent-keyboard-navigation helper.
- Prevented the timeline from materializing a second UIKit subtitle text input
  while the subtitle-editor list owns the active editing session.
- A suppressed timeline text input now starts unfocused and immediately clears
  stale focus if suppression begins.
- Kept only deliberate software-keyboard routes: pencil entry, explicit system
  keyboard hide, active row/segment transfer, playback suspension, and
  playback-stop caret restoration.
- Added policy and source regression tests for the single-input-owner contract.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.38`).
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v370-version-pin-20260718T182419Z.xcresult`
- Focused keyboard/source suites: **82/82 PASS**, xcresult:
  `ios/Reports/Tests/v370-keyboard-single-owner-focused-20260718T182226Z.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/v370-generic-build.log`
- Connected iPad build/install/launch: PASS:
  `ios/Reports/Logs/v370-device-build.log`,
  `ios/Reports/Logs/v370-device-install.log`,
  `ios/Reports/Logs/v370-device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.38 (370)`:
  `ios/Reports/Logs/v370-device-readback.log`
- Post-install app-container log audit:
  `ios/Reports/BetaDeviceTest/v370-device-log-audit-20260718T182729Z/`.
  The fresh build-370 launch session contains no keyboard/focus transition,
  because no post-install editing interaction was performed; interactive
  no-flicker behavior remains a separate physical-device proof gate.
