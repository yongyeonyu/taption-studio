# RELEASE v01.03.67

Release app version: `01.03.67`
Document version: `01.03.67-ios`
App build number: `399`

Status: `KEYBOARD_RECONNECT_AND_IMMEDIATE_SUBTITLE_REFRESH` /
`FOCUSED_PASS` / `GENERIC_BUILD_PASS` / `NOT_UPLOADED`

## Scope

- Normalizes external-keyboard disconnect/reconnect responder ownership,
  clears stale explicit-hide state and prevents delayed software-keyboard hide
  notifications from dismissing a newly focused hardware-keyboard editor.
- Publishes the committed subtitle presentation after split, merge and related
  structural edits so subtitle-editor rows and timeline segment text refresh
  immediately without waiting for a later interaction.
- Treats an unmodified Left, Right, Up or Down arrow press during playback as
  stop-at-current-playhead only and consumes held-key repeats until key-up.
  Existing Shift, Control, Option/Alt and Escape arrow chords remain unchanged.

## Verification

- Connected-iPad focused keyboard, text-input and timeline-cache tests:
  `191/191 PASS`.
- Generic iOS build: PASS.
- Focused xcresult:
  `ios/Reports/TestResults/release-01.03.67-399-focused-device-20260720-011500.xcresult`.
- Logs: `ios/Reports/Logs/release-01.03.67-399-focused-device-test-20260720-011500.log`
  and `ios/Reports/Logs/release-01.03.67-399-generic-build-20260720-010626.log`.
- Full `TaptionTests` was intentionally not run because the retained
  `Import.swift:677` crash is outside this release scope.
- TestFlight archive/upload was not requested or performed. Connected-device
  install/readback remains a separate proof gate.
