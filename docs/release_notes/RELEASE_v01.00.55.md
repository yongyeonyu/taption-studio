# RELEASE v01.00.55

Release date: 2026-07-03
Phase: IOS_EDITOR_RELEASE_V01_00_55
Base branch: `main`
Immediately previous release: `v01.00.54`
Release app version: `01.00.55`
Document version: `01.00.55-ios`
App build number: `112`

## Summary

v01.00.55 carries the post-01.00.54 App Store Connect account readiness probe
and high-tier STT2 source mitigation checkpoint onto the internal TestFlight
train. There is no new editor behavior claim in this release; connected-device
behavior proof remains separate from upload validity.

## Changes

- Adds a read-only App Store Connect account readiness probe showing that the
  current build was uploaded and valid while App Store Text/metadata remains
  account-side closeout work.
- Adds a dedicated internal STT2 candidate prewarm lane so queued high-tier STT2
  preparation is isolated from STT1 recognition runtime ownership.
- Keeps public/default high-tier STT exposure, Recognition Medium, RNNoise,
  physical touch XCUITest, future-device proof, and App Store account-side
  metadata/pricing/screenshots/privacy gates intentionally blocked until their
  required owner/device/account evidence exists.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.55`.
- `git diff --check` passed.
- Focused version test passed on iPad Air 13-inch (M4) simulator by explicit
  simulator ID after name-only destination matched duplicate devices:
  `TaptionTests/versionMatchesCurrentReleaseCheckpoint`.
- `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`
  passed.
- `python3 -m unittest ios/Scripts/test_audit_paid_public_release_surface.py ios/Scripts/test_audit_app_store_connect_account_probe.py`
  passed.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.55-112.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.55-112/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `1e2015b1-f9dc-43dd-b762-c4a298afdade`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.1MB`.
- Read-only App Store Connect account probe was refreshed for `01.00.55 (112)`;
  build `112` is valid, but App Store Text for version `01.00.55` has not been
  created in App Store Connect.

## Next Owner

Account-side App Store metadata, privacy answers, pricing, screenshots, and
review notes remain separate closeout work.
