# RELEASE v01.01.79

Release app version: `01.01.79`
Document version: `01.01.79-ios`
App build number: `211`

## Scope

- Carries the proven external-keyboard normal-layout contract from
  `01.01.78 (210)`.
- Seeds a test-only temporary subtitle so the physical gate can also verify
  inline text editing without altering the production project.

## Validation

- Focused layout and orientation policy tests: PASS (`14/14`).
- Generic iOS build: PASS
  (`ios/Reports/Logs/external-keyboard-normal-ui-generic-211.log`).
- Connected iPad external-keyboard normal-layout and inline-edit gate: PASS;
  combined focused result `15/15`, `hardwareKeyboard 1`, effective layout
  height `0`, `landscape_normal`, editing active and no `frame.landscape.*`.
- Screenshot:
  `ios/Reports/XCResult/external-keyboard-normal-ui-211-attachments/A91CF137-EF93-497C-A1E4-E41AF24D8BF8.png`.
