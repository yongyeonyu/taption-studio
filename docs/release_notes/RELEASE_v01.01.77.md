# RELEASE v01.01.77

Release app version: `01.01.77`
Document version: `01.01.77-ios`
App build number: `209`

## Scope

- Carries the external-keyboard normal-layout contract from `01.01.76 (208)`.
- Adds a physical-device accessibility seam that independently reports actual
  hardware-keyboard presence, effective layout height, UI mode and editing
  state without relying on the unstable `screen.editor` container.

## Validation

- Focused layout and orientation policy tests: PASS (`14/14`).
- Generic iOS build: PASS
  (`ios/Reports/Logs/external-keyboard-normal-ui-generic-209.log`).
- Connected iPad external-keyboard layout gate: correctly FAIL-CLOSED because
  the app reported `hardwareKeyboard 0 | layoutKeyboardHeight 0 | uiMode
  landscape_normal | editing 0`. This proves no keyboard was connected during
  the run; it does not validate the requested physical-keyboard behavior.
