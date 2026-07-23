# Versioning

## Source of truth

- App version: `ios/Taption/Core/Common/AppVersion.swift`
- Xcode app version: `MARKETING_VERSION`
- Xcode build: `CURRENT_PROJECT_VERSION`
- Release note: `docs/release_notes/RELEASE_v<version>.md`

Do not copy a current version number into index or planning documents.

## Increment rule

- Installing changed Taption app code on a physical device increments the patch
  version and build number together.
- A changed physical-device candidate receives a matching release note.
- Re-running unchanged tests or reinstalling only a test runner does not create
  another app version.
- TestFlight/App Store submissions use the exact validated source version and
  build; do not restamp after validation without rerunning the affected gates.

## Validation

```bash
cd ios
Scripts/validate_version.sh
```

The script must confirm agreement between source, Xcode settings and the release
note before build/install/upload claims.

Commit, push, merge and release actions require the owner's explicit request.
