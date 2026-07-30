# Taption version contract

Use `$taption-release-version` for the bump workflow. This document defines the
facts that must agree.

## Sources of truth

- App version and build:
  `ios/Taption/Core/Common/AppVersion.swift`
- Xcode app version/build:
  `ios/taption.xcodeproj/project.pbxproj`
- Release checkpoint:
  `ios/TaptionTests/TaptionTests.swift`
- Candidate metadata and gates:
  `docs/release_notes/RELEASE_v<version>.md`

`EngineVersion.current` is independent from the app version.
`docs/release_notes/` contains only the note matching `AppVersion.current`;
older candidates remain in Git history.

## Agreement contract

A physical-device candidate with changed app code advances patch and build
together. The same version/build must appear in:

- `AppVersion.current` and `AppVersion.initialBuildNumber`;
- every app-target `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`;
- all four literals in `versionMatchesCurrentReleaseCheckpoint()`;
- the release-note filename, title, release/document/build metadata and
  `## Evidence status`.

The tracked Xcode project path is lower-case
`ios/taption.xcodeproj/project.pbxproj`. A capitalized staging path can silently
miss it on a case-insensitive filesystem.

Re-running unchanged tests or reinstalling only a test runner does not create a
new app version. Code added after a candidate bump is not installed under that
old label.

Do not copy the live version into index or planning documents.

## Mechanical validator

`ios/Scripts/validate_version.sh` verifies:

- app/Xcode version and build agreement;
- checkpoint literals;
- release-note title, metadata and Evidence status;
- exactly one active release note;
- engine version uniqueness and format;
- required engine layers and UI-framework import boundary.

The script performs static checks. It does not prove checkpoint-test execution,
build, install, readback or runtime behavior.

Commit, push, merge and release actions require the owner's explicit request.
