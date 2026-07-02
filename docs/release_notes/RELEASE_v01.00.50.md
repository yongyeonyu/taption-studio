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

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.50`.
- Focused portrait/future-device validation passed:
  `python3 -m unittest ios/Scripts/test_analyze_beta_device_test.py ios/Scripts/test_audit_future_device_readiness.py`.
- `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`
  passed with the expected low-end phone proof blocker still open.
- `python3 ios/Scripts/analyze_beta_device_test.py --log ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/beta-device-test.jsonl --artifact-dir ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/device-test-output --require-ok --require-portrait-real-device-keyboard-flow --require-portrait-touch-target-overlap-proof`
  passed with failures `[]`.
- Previous connected-iPad portrait keyboard/touch proof reference:
  `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.50-106.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.50-106/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `e9e6acb8-db53-4a41-80cf-35f1ebcda8c4`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

Current-head connected-iPad NLE behavior proof, representative AV1 route
thermal/performance/cancel/retry proof, Medium, App Store public support URL,
touch/L-handle physical XCUITest, low-end future iPhone support, RNNoise
acceptance, and full NLE completion remain separate open gates documented in
`ACTION_ITEMS.md`.
