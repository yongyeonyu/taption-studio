# RELEASE v01.03.66

Release app version: `01.03.66`
Document version: `01.03.66-ios`
App build number: `398`

Status: `KEYBOARD_AND_WAVEFORM_STABILITY` /
`FOCUSED_224_PASS` / `GENERIC_BUILD_PASS` / `NOT_UPLOADED`

## Scope

- Presents a validated waveform cache immediately, refreshes it in the
  background and keeps incomplete waveform generations hidden so project-open
  loading does not flash transient waveform geometry.
- Stabilizes external-keyboard edit exit and responder handoff, preserves the
  current subtitle focus during keyboard navigation, and routes held shortcut
  chords through the accelerated playback and boundary-adjustment paths.
- Moves Up/Down to the current editing subtitle's exact start/end frame instead
  of skipping to an adjacent subtitle.
- Converts a selected silence segment into a new subtitle when Return is
  pressed from either hardware-keyboard or software-keyboard retention input.
- Lets Ctrl/Command and Option/Alt boundary adjustments consume an attached
  silence segment while extending the selected subtitle, without changing the
  existing real-subtitle overwrite and merge-popup contract.

## Verification

- Connected-iPad focused keyboard, text-input, boundary, waveform-cache and
  device-policy tests: **224/224 PASS**, failures `0`, skipped `0`.
- xcresult:
  `ios/Reports/TestResults/release-01.03.66-398-focused-20260720-002308.xcresult`.
- Generic iOS build: PASS.
- Logs: `ios/Reports/Logs/release-01.03.66-398-focused-test-20260720-002308.log`
  and `ios/Reports/Logs/release-01.03.66-398-generic-build-20260720-002308.log`.
- Full `TaptionTests` was intentionally not run because the retained
  `Import.swift:677` crash is outside this release scope.
- TestFlight archive/upload was not requested or performed. Connected-device
  install/readback remains a separate proof gate.
