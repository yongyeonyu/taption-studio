# RELEASE v01.03.44

Release app version: `01.03.44`
Document version: `01.03.44-ios`
App build number: `376`

Status: `HARDWARE_KEYBOARD_EDITING_HARDENING` / `CONNECTED_IPAD_INSTALL_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Makes hardware-keyboard F2 editing focus the selected subtitle immediately in
  both the subtitle editor and timeline segment.
- Supports accelerated held-arrow navigation and Enter/Escape editing exit
  while preserving Shift+Enter subtitle line breaks.
- Makes the hardware-keyboard subtitle split flow move its slice head with the
  arrow keys and confirm and close with Enter.
- Keeps subtitle editor focus, timeline selection and the canonical text
  responder synchronized across these keyboard transitions.

## Verification

- Connected-iPad focused keyboard/editing tests: **64/64 PASS**.
- Generic iOS build: PASS.
- `validate_version.sh`: PASS (`Version OK: 01.03.44`).
