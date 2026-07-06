# RELEASE v01.00.61

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_61
Base branch: `main`
Immediately previous release: `v01.00.60`
Release app version: `01.00.61`
Document version: `01.00.61-ios`
App build number: `118`

## Summary

v01.00.61 carries the current editor stabilization batch onto a new internal
TestFlight build. It keeps TestFlight delivery, connected-device install, and
runtime behavior proof as separate evidence surfaces.

## Changes

- Improves waveform loading responsiveness and cache behavior from the current
  dirty editor batch.
- Adds visible blue 50% opacity one-pixel borders to waveform clip-segment
  boxes so separated clips are easier to distinguish.
- Carries the current subtitle-frame text layout and editor frame hardening
  work into the new delivery build.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.61`.
- `git diff --check` passed.
- Generic iOS build passed:
  `xcodebuild -project taption.xcodeproj -scheme Taption -destination
  'generic/platform=iOS' -derivedDataPath /tmp/taption-010061-118-package-dd
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile
  -skipPackagePluginValidation -skipMacroValidation build -quiet`.

## Release Delivery

- Release archive passed:
  `ios/Reports/Archives/Taption-01.00.61-118.xcarchive`.
- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.61-118/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `118`; delivery UUID
  `2bf83985-935a-4d82-801e-aba68dc51e5a`.
- IPA size: `27M` (`27.0MB`); app bundle `43.4MB`; archive `99.6MB`;
  executable `42.4MB`; IPA sha256
  `cbda628f361ebec534f9f3f1e8afc2edf7cc8d2fc0afeefddee08aebfd181868`.
  Size evidence:
  `docs/validation_evidence/release_binary_size_observations_01.00.61_118.json`.

## Next Owner

Fresh connected-iPad runtime proof for the changed editor workflows remains a
separate follow-up from this TestFlight delivery proof.
