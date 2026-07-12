# RELEASE v01.01.76

Release app version: `01.01.76`
Document version: `01.01.76-ios`
App build number: `208`

## Scope

- Keeps the normal editor layout and orientation options unchanged when an
  external keyboard connects or disconnects.
- Preserves external-keyboard text editing and keyboard shortcuts without
  reserving software-keyboard layout height.

## Validation

- Focused layout and orientation policy tests: PASS (`14/14`).
- Generic iOS build: PASS.
- Connected iPad UI test: FAIL before contract assertion because the physical
  iPad accessibility tree omitted the `screen.editor` container. The captured
  hierarchy showed the normal full-height layout and no `frame.landscape.*`,
  but this checkpoint is not promoted as completed proof.
