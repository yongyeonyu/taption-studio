# Taption 01.03.72 (404)

- Release app version: `01.03.72`
- Document version: `01.03.72-ios`
- App build number: `404`
- Bundle identifier: `com.taption.app`

## Software keyboard editing

- Preserved the software keyboard and subtitle editing session across playback,
  playback stop, previous/next boundary navigation, one-frame cursor movement,
  and subtitle-row focus transfer.
- Added a fail-closed connected-device probe that records the actual keyboard
  height, hardware-keyboard state, editing session, text-input registration,
  and first-responder state after every editing action.
- Kept the existing editing UI, gestures, keyboard dismissal contract, and
  subtitle behavior unchanged.

## Performance

- Made the high-volume keyboard function-entry audit trace opt-in through
  `TAPTION_KEYBOARD_LIFECYCLE_TRACE=1`.
- The default editing path no longer creates per-call dictionaries, takes the
  diagnostics lock, switches to the main actor, serializes JSON, or schedules
  disk writes for function-entry auditing.
- Semantic keyboard, responder, focus, touch, and editing events remain enabled
  by default and continue to provide runtime behavior evidence.

## Validation

- Connected-iPad software-keyboard editing scenario: `17/17 PASS`.
- Software keyboard height remained `498pt` through edit entry, playback,
  playback stop, navigation, and subtitle focus transfer.
- Connected-iPad focused editing and keyboard tests: `246/246 PASS`.
- Function-entry audit records in the current session: default `0`, opt-in
  diagnostic run `821`; semantic input records remained `332` in both runs.
- Generic iOS build, final release install/readback, and Git release checkpoint
  are recorded separately during closeout.
- Full `TaptionTests` was not run because the known `Import.swift:677`
  pre-existing crash remains outside this change.
- Real-device XCUITest remains blocked before product assertions by the current
  DeviceSupport/automation-mode infrastructure error.
