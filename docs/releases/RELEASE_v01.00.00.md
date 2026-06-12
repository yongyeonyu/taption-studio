# RELEASE v01.00.00

Release date: 2026-06-11
Phase: IOS_EDITOR_RELEASE_v01_00_00
Base branch: `main`
Immediately previous release: `v00.00.10`
Release app version: `01.00.00`
Document version: `01.00.00-ios`
TestFlight build number: `24`

## Summary

v01.00.00 promotes Taption to the first public release candidate line and aligns
the shipping iOS bundle version, App Store Connect metadata, and TestFlight
submission path for the initial App Store review flow.

## Highlights

- **Public Release Candidate Versioning**:
  - Moved the app version from `00.00.10` to `01.00.00` across the shipping iOS
    bundle metadata and runtime version helpers.
  - Advanced the TestFlight/App Store build number to `24` for the next upload.
- **App Store Connect Metadata Alignment**:
  - Kept the App Store app name as `taption editor`.
  - Updated the subtitle to `Create and Edit Captions`.
  - Aligned the App Store submission version to `01.00.00`.
  - Pointed the support URL to the live Notion-hosted privacy/support page.
- **Submission Prep Continuity**:
  - Preserved the existing description, promotional text, keywords, and iPad-first
    release messaging while preparing the next upload and screenshot batch.

## Verification

- `Scripts/validate_version.sh`
- App Store Connect app info shows `taption editor` with subtitle `Create and Edit Captions`
- App Store Connect distribution page shows `iOS 앱 버전 01.00.00`
- Next TestFlight upload must use build `24`
