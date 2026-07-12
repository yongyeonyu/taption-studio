# RELEASE v01.01.64

Release date: 2026-07-12
Phase: DEVICE_MEASUREMENT_INCOMPLETE
Base branch: `main`
Immediately previous device-validated candidate: `v01.01.63`
Release app version: `01.01.64`
Document version: `01.01.64-ios`
App build number: `196`

## Summary

Keep unaccepted third-party model surfaces fail-closed, move the pure RNNoise
cache-drift policy out of the production app target, and generate App Store
submission metadata from the current Xcode version instead of a historical
account probe.

## Validation

- focused provenance/App Store automation tests: PASS.
- generic iOS build and UI build-for-testing: PASS.
- installed app metadata: `01.01.64 (196)`.
- connected-iPad screenshot XCUITest: FAIL after capturing `5/6`; the capture
  test required a Settings outside-tap dismissal before Help and that assertion
  failed. This is not counted as a Settings product failure or a complete
  App Store screenshot set.
- same build will not be reinstalled; the capture-only flow is corrected in the
  next version.
