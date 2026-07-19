# RELEASE v01.03.43

Release app version: `01.03.43`
Document version: `01.03.43-ios`
App build number: `375`

Status: `HARDWARE_KEYBOARD_EDITING_SYNC` / `CONNECTED_IPAD_INSTALL_CANDIDATE` / `NOT_UPLOADED`

## Scope

- Makes hardware-keyboard F2 editing reveal and center the same subtitle in the
  subtitle editor and timeline segment while retaining one canonical text
  responder and caret.
- Keeps subtitle-editor, subtitle-segment and NLE clip highlights synchronized
  with the playhead during an active editing-session playback.
- Preserves normal playback's frozen clip/waveform color contract until pause.
- Retains centered timeline-segment text as the visual editing indicator.

## Verification

- Connected-iPad focused F2, playback selection, clip highlight and version-pin
  tests: **20/20 PASS**.
- Generic iOS build: PASS.
- `validate_version.sh`: PASS (`Version OK: 01.03.43`).
