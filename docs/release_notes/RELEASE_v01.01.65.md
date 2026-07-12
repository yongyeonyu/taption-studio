# RELEASE v01.01.65

Release date: 2026-07-12
Phase: DEVICE_VALIDATED
Base branch: `main`
Immediately previous measurement candidate: `v01.01.64`
Release app version: `01.01.65`
Document version: `01.01.65-ios`
App build number: `197`

## Summary

Capture the current public iPad editor, project browser, subtitle style,
settings, and Help surfaces in one selected physical-device UI test without
coupling the capture flow to popup-dismiss behavior.

## Validation

- version validation: PASS.
- focused provenance/App Store automation: `43/43` PASS.
- generic iOS build and UI build-for-testing: PASS.
- connected-iPad selected screenshot XCUITest: `1/1` PASS.
- six current public iPad surfaces exported and visually inspected at
  `docs/handoff/screenshots/app_store_submission_v01.01.65/`.
- every normalized PNG is `2732x2048`; the Help surface displays
  `Version v01.01.65`.
- installed app metadata: `01.01.65 (197)`.
- screenshot presence and local App Store Text readiness do not prove account
  upload, pricing, privacy, review-note, or screenshot approval.
