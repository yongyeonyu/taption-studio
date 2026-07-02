# RELEASE v01.00.56

Release date: 2026-07-03
Phase: IOS_EDITOR_RELEASE_V01_00_56
Base branch: `main`
Immediately previous release: `v01.00.55`
Release app version: `01.00.56`
Document version: `01.00.56-ios`
App build number: `113`

## Summary

v01.00.56 carries the post-01.00.55 release-gate hardening work onto the
internal TestFlight train. There is no new editor behavior claim in this
release; connected-device behavior proof remains separate from upload validity.

## Changes

- Adds a user-visible Whisper model storage surface audit for
  `Documents/WhisperModels/Menu`, install metadata hydration, legacy
  Application Support migration, and HuggingFace cache migration.
- Tightens RNNoise source/model acceptance so a missing separate model license
  keeps RNNoise safely blocked before app-target runtime integration.
- Tightens high-tier STT exposure so public/default STT2 Large exposure remains
  blocked until owner enablement and fresh connected-device prepare mitigation
  proof exist.
- Tightens future-device readiness so iPhone target expansion cannot pass unless
  low-end phone connected-device performance proof is present.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.56`.
- `git diff --check` passed.
- `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py ios/Scripts/test_audit_whisper_model_storage_surface.py ios/Scripts/test_audit_rnnoise_source_model_acceptance.py ios/Scripts/test_audit_high_tier_ensemble_exposure_gate.py`
  passed with 21 tests.
- `python3 ios/Scripts/audit_future_device_readiness.py --repo-root . --require-blocked`
  passed.
- `python3 ios/Scripts/audit_device_surface_release_scope.py --repo-root . --require-pass`
  passed.
- `python3 ios/Scripts/audit_app_store_connect_account_probe.py --repo-root . --require-blocked`
  passed after refreshing the read-only App Store Connect proof for build `113`.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.56-113.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.56-113/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `81a21000-87df-4566-8dbc-d3ee2b989c4e`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.1MB`.
- Read-only App Store Connect account probe was refreshed for `01.00.56 (113)`;
  build `113` is valid, but App Store Text for version `01.00.56` has not been
  created in App Store Connect.

## Next Owner

Account-side App Store metadata, privacy answers, pricing, screenshots, review
notes, connected-device Medium/all-model lifecycle proof, low-end iPhone
performance proof, RNNoise acceptance, and high-tier STT owner enablement remain
separate closeout work.
