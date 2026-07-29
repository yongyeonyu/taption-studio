# Versioning

## Source of truth

- App version: `ios/Taption/Core/Common/AppVersion.swift`
  (`AppVersion.current`; `releaseTag`/`documentVersion` derive from it)
- App build number: `AppVersion.initialBuildNumber`
- Xcode app version: `MARKETING_VERSION` (8 occurrences — every target
  configuration — in `ios/taption.xcodeproj/project.pbxproj`)
- Xcode build: `CURRENT_PROJECT_VERSION` (the same 8 configurations)
- Release-version tripwire test: `ios/TaptionTests/TaptionTests.swift`,
  `versionMatchesCurrentReleaseCheckpoint()`
- Release note: `docs/release_notes/RELEASE_v<version>.md`

Engine contract version (`ios/Taption/Core/Engine/EngineVersion.swift`) is
independent of the app version and must appear exactly once under
`ios/Taption`. `validate_version.sh` enforces both facts.

Do not copy a current version number into index or planning documents.

## Bump checklist

Every site below must move together. `validate_version.sh` does **not** cover
site 2, so a bump that skips it builds and validates cleanly and then fails
exactly one test.

1. `ios/Taption/Core/Common/AppVersion.swift` — 2 literals:
   `current` and `initialBuildNumber`.
2. `ios/TaptionTests/TaptionTests.swift` —
   `versionMatchesCurrentReleaseCheckpoint()`, **4 literals**:
   `AppVersion.current`, `AppVersion.releaseTag` (`v`-prefixed),
   `AppVersion.documentVersion` (`-ios`-suffixed) and
   `AppVersion.initialBuildNumber`. Not checked by `validate_version.sh`;
   this is the step most often missed.
3. `ios/taption.xcodeproj/project.pbxproj` — `MARKETING_VERSION` in all 8
   target build configurations and `CURRENT_PROJECT_VERSION` in the same 8.
   (The file holds 10 configurations; the project-level Debug/Release pair
   carries neither key. `validate_version.sh` compares the unique values, so a
   partial edit fails the script.) Add with the lower-case path
   `ios/taption.xcodeproj/project.pbxproj`.
4. `docs/release_notes/RELEASE_v<version>.md` — a new note carrying the exact
   lines `Release app version: \`<version>\``,
   `Document version: \`<version>-ios\`` and
   `App build number: \`<build>\`` (or `TestFlight build number: \`<build>\``).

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

The script confirms:

- `AppVersion.current` matches every `MARKETING_VERSION`, and the format is
  `NN.NN.NN`;
- `CURRENT_PROJECT_VERSION` is present and matches the release note's build
  number;
- the release note for the current version exists and carries the exact
  version/document-version lines;
- `EngineVersion.current` exists, is well-formed and its literal appears
  exactly once under `ios/Taption`;
- the five engine layers (`Frame`, `Presentation`, `Policy`, `Waveform`,
  `Sync`) exist and no file under `ios/Taption/Core/Engine` imports
  UIKit/SwiftUI/AppKit.

It does **not** check `TaptionTests.swift`. Prove that separately by running
`versionMatchesCurrentReleaseCheckpoint()` — with parentheses in the selector,
or the run executes 0 tests and falsely passes.

Commit, push, merge and release actions require the owner's explicit request.
