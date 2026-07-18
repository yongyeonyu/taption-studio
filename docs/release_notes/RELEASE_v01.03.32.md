# RELEASE v01.03.32

Release app version: `01.03.32`
Document version: `01.03.32-ios`
App build number: `364`

Status: `PENCIL_ENTRY_FOCUS_RECOVERY` / `CONNECTED_IPAD_INSTALLED` / `NOT_UPLOADED`

## Scope

- Pencil entry now reasserts the subtitle-editor focus across transient
  software-keyboard layout replacements.
- The bounded retry stops as soon as the requested row owns first responder,
  when editing exits, or when the user explicitly hides the keyboard.
- Focus lifecycle diagnostics distinguish scheduling, layout reassertion,
  acquisition, explicit-hide cancellation, and retry exhaustion.

## Verification

- `validate_version.sh`: PASS (`Version OK: 01.03.32`)
- Version checkpoint test: **1/1 PASS**, xcresult:
  `ios/Reports/Tests/v364-version-pin-20260718.xcresult`
- Focused Swift tests: **4/4 PASS**, xcresult:
  `ios/Reports/Tests/pencil-entry-focus-20260718/pencil-entry-focus-adjacent.xcresult`
- Generic iOS build: PASS:
  `ios/Reports/Logs/pencil-entry-focus-generic-build.log`
- Connected iPad device build/install/launch: PASS:
  `ios/Reports/Logs/v364-device-build.log`,
  `ios/Reports/Logs/device-install.log`,
  `ios/Reports/Logs/device-launch.log`
- Connected iPad readback: PASS,
  `com.taption.app 01.03.32 (364)`:
  `ios/Reports/Logs/v364-device-readback.log`
