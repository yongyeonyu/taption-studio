# RELEASE v01.00.52

Release date: 2026-07-03
Phase: IOS_EDITOR_RELEASE_V01_00_52
Base branch: `main`
Immediately previous release: `v01.00.51`
Release app version: `01.00.52`
Document version: `01.00.52-ios`
App build number: `109`

## Summary

v01.00.52 carries the NLE completion closeout and physical XCUITest preflight
hardening into the internal TestFlight train. The NLE proof remains the
build108 connected-iPad baseline, while host Automation Mode failures are now
reported as pre-test blockers instead of being misread as touch/L-handle
behavior failures.

## Changes

- Closes the Complete NLE playback optimization action item with a strict
  completion audit requiring every NLE proof case to be proved.
- Moves the completed NLE item out of the live queue while preserving the
  connected-iPad playback, visual, and AV1 route/cancel proof paths.
- Hardens comprehensive physical XCUITest reporting so host Automation Mode
  blockers record `blocked_before_test_body` and fail source/log evidence
  instead of creating a false pass.
- Keeps touch latency, Medium model lifecycle, App Store public URL, future
  device support, high-tier STT/VAD ensemble, and RNNoise acceptance as separate
  live gates.

## Validation

- `python3 -m unittest ios/Scripts/test_audit_nle_goal_completion.py` passed.
- The NLE completion gate had already passed on the build108 connected-iPad
  proof baseline; build109 release validation keeps that as baseline evidence
  and does not claim a new build109 behavior proof.
- `python3 -m unittest ios/Scripts/test_write_comprehensive_xcui_device_report.py`
  passed.
- `python3 -m unittest ios/Scripts/test_audit_xcui_automation_mode_preflight.py`
  passed.
- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.52`.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  passed.
- Focused Swift version test passed on `CodexIPad`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.52-109.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.52-109/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `1d016cc5-0c13-49b8-bdab-2b44b1ed5677`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

Touch-drag latency remains blocked on host Automation Mode for physical
XCUITest body execution. Medium model lifecycle, App Store public rendered
support URL, iPad portrait/iPhone support, high-tier STT1+STT2+VAD, and RNNoise
acceptance remain separate open gates documented in `ACTION_ITEMS.md`.
