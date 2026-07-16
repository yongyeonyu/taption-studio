# RELEASE v01.02.67

Release app version: `01.02.67`
Document version: `01.02.67-ios`
App build number: `299`

Status: `IPHONE_EXIT_BEHAVIOR_PASS` / `AUTOMATION_ASSERTION_FIX_REQUIRED` / `NOT_UPLOADED`

## Changes

- Keeps the compact Phone File/Exit lane above the seven-button transport lane
  for hit testing where their narrow-width frames overlap.
- Targets the editor Exit accessibility identifier directly and validates the
  device-specific Home surface after closing a loaded session.

## Validation

- `git diff --check` and version validation: PASS.
- Generic iOS build-for-testing: PASS.
- Connected-iPhone loaded-session Exit behavior: PASS. The final xcresult UI
  hierarchy is the compact Phone Home (`File / Video / Project / Help / Exit`)
  and contains no `screen.editor`.
- The XCUITest result is FAIL because its post-tap device branch used the
  landscape window width (`852`) and selected the iPad assertion. This is a
  harness false negative, not a product behavior failure. Evidence:
  `ios/Reports/TestResults/phase1-s-v299-iphone-exit-physical.xcresult`.
- The corrected assertion must be rerun on `01.02.68 (300)` or later.
- Build/install, automated behavior, manual visual UX, and TestFlight state
  remain separate proof surfaces.
