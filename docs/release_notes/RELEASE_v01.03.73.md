# Taption 01.03.73 (405)

- Release app version: `01.03.73`
- Document version: `01.03.73-ios`
- App build number: `405`
- Bundle identifier: `com.taption.app`

## Summary

- Adds native Shift+Arrow text selection while the subtitle text editor is active.
- Shift+Left and Shift+Right extend, shrink, and cross the original caret one character at a time.
- Shift+Up selects from the caret to the beginning of the subtitle text.
- Shift+Down selects from the caret to the end of the subtitle text.
- Keeps existing non-editing keyboard shortcuts and standalone Shift behavior unchanged.
- Uses UIKit `UITextInput` positions and ranges directly; no third-party dependency is added.

## Validation

- Connected-iPad focused device tests: 57/57 PASS.
- Dedicated connected-iPad app-integrated selection probe: 1/1 PASS.
- Live editor evidence confirmed the subtitle editor was editing, its text view was first responder, and the four selection ranges were produced:
  - Shift+Left: `{11, 2}`
  - Shift+Right: `{13, 2}`
  - Shift+Up: `{0, 13}`
  - Shift+Down: `{13, 13}`
- Focused result bundle: `ios/Reports/TestResults/release-01.03.72-404-shift-arrow-selection-focused-device-20260720-035303.xcresult`
- Focused test log: `ios/Reports/Logs/release-01.03.72-404-shift-arrow-selection-focused-device-test-20260720-035303.log`
- App-integrated evidence: `ios/Reports/BetaDeviceTest/release-01.03.72-404-shift-arrow-selection-dedicated-device-20260720-035726/beta-device-test.jsonl`
- Full `TaptionTests` was not run because of the pre-existing `Import.swift:677` crash restriction.

## Release gates

- Generic iOS build, connected-iPad install/readback, commit, and push are recorded separately at closeout.
- The connected iPhone is not changed.
- No TestFlight archive or upload is included.
