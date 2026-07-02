# RELEASE v01.00.54

Release date: 2026-07-03
Phase: IOS_EDITOR_RELEASE_V01_00_54
Base branch: `main`
Immediately previous release: `v01.00.53`
Release app version: `01.00.54`
Document version: `01.00.54-ios`
App build number: `111`

## Summary

v01.00.54 carries the App Store support/marketing URL source update and the
post-01.00.53 live queue audit onto the internal TestFlight train. There is no
new editor behavior claim in this release; connected-device behavior proof
remains separate from upload validity.

## Changes

- Points the App Store marketing and support URL source to the public GitHub
  support README so both URLs render without owner-private access.
- Preserves the paid-upfront public release surface audit: no ads, no public
  Remove Ads upsell, and privacy URL proof remains separate.
- Keeps the remaining live queue intentionally gated: touch physical XCUITest,
  Recognition Medium lifecycle, account-side App Store closeout, future device
  proof, high-tier STT1+STT2+VAD, and RNNoise acceptance remain open.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with
  `Version OK: 01.00.54`.
- `git diff --check` passed.
- Focused version test passed on iPad Air 13-inch (M4) simulator:
  `TaptionTests/versionMatchesCurrentReleaseCheckpoint`.
- `python3 ios/Scripts/audit_paid_public_release_surface.py --repo-root . --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260703.json --require-pass`
  passed.
- Generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.54-111.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.54-111/Taption.ipa`.
- TestFlight upload passed and App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY`. Delivery UUID:
  `351145f1-610c-4ad0-92e7-d82851272467`.
- Binary-size observation was refreshed at
  `docs/validation_evidence/release_binary_size_observations.json`; IPA size is
  `25.6MB`, app bundle size is `41.9MB`, and archive size is `93.0MB`.

## Next Owner

The App Store support/marketing URL proof is now included in the release
binary/source checkpoint. Account-side App Store metadata, privacy answers,
pricing, screenshots, and review notes remain separate closeout work.
