# RELEASE v01.03.35

Release app version: `01.03.35`
Document version: `01.03.35-ios`
App build number: `367`

Status: `KEYBOARD_LIFECYCLE_CLEANUP` / `EDITOR_UI_ALIGNMENT` / `WAVEFORM_TIMING` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- Removed the obsolete timeline text-input end-editing path that could re-arm
  software-keyboard focus after an intentional edit exit, fast scrub, or
  playback transition.
- Restricted direct first-responder acquisition and resignation to the five
  canonical keyboard lifecycle owners and added source diagnostics to prevent
  stray keyboard invocations from returning.
- Kept software-keyboard editing rows stable while scrolling and aligned the
  edit-mode video, touchpad, time-tag, and timeline presentation geometry.
- Corrected waveform duration mapping so the rendered waveform remains aligned
  with the loaded media duration.
- Extended accent-theme roles to previously fixed-color editor controls.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.35`)
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v367-version-pin-20260719-0150.xcresult`
- Focused keyboard/UI/waveform tests: **252/252 PASS**, xcresult:
  `ios/Reports/Tests/owner-ui-keyboard-waveform-v367-rerun-20260719-014041.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/v367-generic-build.log`
- Connected iPad device build/install/launch: PASS:
  `ios/Reports/Logs/v367-device-build.log`,
  `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/v367-device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.35 (367)`:
  `ios/Reports/Logs/v367-device-readback.log`
