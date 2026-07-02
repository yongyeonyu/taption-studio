# RELEASE v01.00.53

Release date: 2026-07-03
Phase: IOS_EDITOR_RELEASE_V01_00_53
Base branch: `main`
Immediately previous release: `v01.00.52`
Release app version: `01.00.53`
Document version: `01.00.53-ios`
App build number: `110`

## Summary

v01.00.53 carries the hidden/internal STT2 queued-UI mitigation into the
internal TestFlight train. The public/default Recognition path remains
single-model; the high-tier STT1+STT2+VAD ensemble remains safely blocked until
owner enablement and fresh connected-device Large prepare mitigation proof.

## Changes

- Changes the hidden/internal STT2 candidate lane from `on` to `queued` before
  and during recognition so source UI no longer implies immediate public/default
  STT2 execution.
- Adds explicit STT2 prepare mitigation log fields:
  `stt2_prepare_mitigation_policy=explicit_queued_ui` and
  `stt2_prepare_mitigation_status=source_ui_queue_only_no_public_exposure`.
- Extends the high-tier ensemble exposure audit and focused tests so the lane
  stays safe-blocked while Large prepare still needs device-proofed mitigation.
- Updates ACTION_ITEMS and proof evidence to keep connected-device prepare
  proof, owner enablement, prewarm, prepared-cache reuse, and queued UI release
  design as separate gates.

## Validation

- `git diff --check` passed.
- `python3 -m unittest ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
  passed.
- `python3 ios/Scripts/audit_high_tier_ensemble_exposure_gate.py --repo-root . --require-blocked`
  passed with `status=blocked`, `safely_blocked=true`, and no findings.
- Focused Swift STT2 queued UI tests passed on iPad Air 13-inch (M4)
  simulator:
  `ContentViewModelTests/whisperMenuTogglesFixedSTT2CandidateWithoutStartingRuntime`
  and
  `ContentViewModelTests/whisperMenuStartLogsFixedSTT2CandidateWhenEnabled`.
- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.53`.
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
  passed.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.53-110.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.53-110/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `3bccbdaa-5b0a-415f-b9f5-77f7b08457a7`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

Touch-drag latency remains blocked on host Automation Mode for physical
XCUITest body execution. Medium model lifecycle, App Store public rendered
support URL, iPad portrait/iPhone support, high-tier STT1+STT2+VAD connected
device prepare mitigation, and RNNoise acceptance remain separate open gates
documented in `ACTION_ITEMS.md`.
