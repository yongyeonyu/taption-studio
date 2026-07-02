# RELEASE v01.00.50

Release date: 2026-07-02
Phase: IOS_EDITOR_RELEASE_V01_00_50
Base branch: `main`
Immediately previous release: `v01.00.49`
Release app version: `01.00.50`
Document version: `01.00.50-ios`
App build number: `106`

## Summary

v01.00.50 ships the iPad portrait keyboard and touch-target proof closeout to
TestFlight. The app binary remains the paid-first Taption editor path with the
same visible runtime surface as v01.00.49.

## Changes

- Carries the connected-iPad portrait keyboard flow proof into the release
  train.
- Carries the connected-iPad portrait touch-target overlap proof into the
  release train.
- Keeps current-head NLE behavior proof, representative AV1 route
  thermal/performance/cancel/retry proof, Medium model enablement, and
  account-side App Store closeout as separate open gates.

## Validation

- `git diff --check` pending.
- `cd ios && Scripts/validate_version.sh` pending.
- Focused portrait/future-device validation pending.
- Previous connected-iPad portrait keyboard/touch proof reference:
  `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`.

## Release Delivery

- Release archive pending:
  `ios/Reports/Archives/Taption-01.00.50-106.xcarchive`.
- App Store Connect export pending:
  `ios/Reports/TestFlightExport/01.00.50-106/Taption.ipa`.
- TestFlight upload pending.
- Binary-size observation pending.

## Next Owner

Current-head connected-iPad NLE behavior proof, representative AV1 route
thermal/performance/cancel/retry proof, Medium, App Store public support URL,
touch/L-handle physical XCUITest, low-end future iPhone support, RNNoise
acceptance, and full NLE completion remain separate open gates documented in
`ACTION_ITEMS.md`.
