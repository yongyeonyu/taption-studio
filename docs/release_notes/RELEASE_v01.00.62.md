# RELEASE v01.00.62

Release date: 2026-07-06
Phase: IOS_EDITOR_RELEASE_V01_00_62
Base branch: `main`
Immediately previous release: `v01.00.61`
Release app version: `01.00.62`
Document version: `01.00.62-ios`
App build number: `119`

## Summary

v01.00.62 carries the post-01.00.61 editor responsiveness fixes on `main`
into a new internal TestFlight build. It keeps TestFlight delivery,
connected-device install, and runtime behavior proof as separate evidence
surfaces.

## Changes

- Retains timeline ruler ticks across a page-aligned content window to reduce
  repeated ruler rebuild work during waveform/timeline navigation.
- Skips same-frame playhead overlay ticks so the overlay does not publish
  unchanged frame state back into the SwiftUI tree.
- Includes the current editor stabilization baseline from v01.00.61.

## Validation

- `cd ios && Scripts/validate_version.sh` passed with `Version OK: 01.00.62`.
- `git diff --check` passed.
- Generic iOS compile build passed:
  `HOME=/tmp/taption-xcode-home-010062-119 xcodebuild -project
  ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS'
  -derivedDataPath /tmp/taption-010062-119-package-dd
  -disableAutomaticPackageResolution -onlyUsePackageVersionsFromResolvedFile
  -skipPackagePluginValidation -skipMacroValidation CODE_SIGNING_ALLOWED=NO
  build -quiet`.
- Release archive passed with signing enabled:
  `ios/Reports/Archives/Taption-01.00.62-119.xcarchive`.

## Release Delivery

- App Store Connect export passed:
  `ios/Reports/TestFlightExport/01.00.62-119/Taption.ipa`.
- TestFlight upload passed. App Store Connect processing returned
  `VALID` / `INTERNAL_ONLY` for build `119`; delivery UUID
  `383ebe2a-b5bf-4993-9df5-dbee6c8e0c40`.
- IPA size: `27M` (`27.0MB`); app bundle `43.4MB`; archive `99.7MB`;
  executable `42.4MB`; IPA sha256
  `790779e201d7128281015f2734e9dc98acb15404a3c775e57cbe46af3a10c318`.
  Size evidence:
  `docs/validation_evidence/release_binary_size_observations_01.00.62_119.json`.

## Next Owner

Fresh connected-iPad runtime proof for the changed editor workflows remains a
separate follow-up from this TestFlight delivery proof.
