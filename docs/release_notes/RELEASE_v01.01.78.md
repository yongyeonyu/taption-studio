# RELEASE v01.01.78

Release app version: `01.01.78`
Document version: `01.01.78-ios`
App build number: `210`

## Scope

- Carries the external-keyboard normal-layout contract and the corrected
  physical-device proof gate from `01.01.77 (209)`.

## Validation

- Focused layout and orientation policy tests: PASS (`14/14`).
- Generic iOS build: PASS.
- Connected iPad layout contract: `hardwareKeyboard 1`; the captured hierarchy
  retained the full-height normal layout and contained no `frame.landscape.*`.
- The combined UI test still failed because the video-only bundled fixture had
  no subtitle text input; external-keyboard inline editing was not judged from
  this checkpoint.
