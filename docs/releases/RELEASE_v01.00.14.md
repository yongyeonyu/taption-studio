# RELEASE v01.00.14

Release date: 2026-06-22
Phase: IOS_EDITOR_RELEASE_V01_00_14
Base branch: `main`
Immediately previous release: `v01.00.13`
Release app version: `01.00.14`
Document version: `01.00.14-ios`
TestFlight build number: `49`

## Summary

v01.00.14 is the project-management closeout release for the Taption iPad
subtitle editor. It adds a first-class Project entry for `.aissproj` files and
turns normal Save into a managed Taption project snapshot under the app
sandbox `Documents/project/` folder.

## Highlights

- **Managed project folder**:
  - Saves `.aissproj` manifests and editable `final.srt` assets inside
    `Documents/project/`.
  - Keeps the latest managed project as the active project identity after Save.
  - Merges `.aissproj` files found in the managed project folder back into
    Recent Projects on app launch.

- **Project open entry**:
  - Adds `Project` beside the main File / Video entry points.
  - Uses a project-only file picker for `.aissproj` while keeping the existing
    import/load path for security scope and repair behavior.

- **Mixed Files / Photos restore support**:
  - Preserves Photos-backed media references through `photo_library_identifier`
    and `ph://` project metadata.
  - Keeps recent mixed media sessions distinct by subtitle path and Photos
    identifier.

- **Save recovery hardening**:
  - Refreshes playback observation after save/ad boundaries.
  - Hardens recent project folder merge against duplicate stored ids.

## Verification

- `git diff --check`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/LocalAISSProjectStoreTests -only-testing:TaptionTests/RecentProjectStoreTests -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportDirectlySavesLoadedSRTFile -only-testing:TaptionTests/ContentViewModelTests/saveWithoutLoadedSRTCreatesManagedProjectFile -only-testing:TaptionTests/ContentViewModelTests/savingImportedAISSProjectAfterAdGateUpdatesOnlyFinalTrack -only-testing:TaptionTests/ContentViewModelTests/localProjectFolderEntriesAppearInRecentProjectsOnLaunch -only-testing:TaptionTests/AppUIStringsTests -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.14-49.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.14-49.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.14-49" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.14-49/Taption.ipa" Scripts/upload_testflight.sh`
- App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 49`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID `f0c674e6-b0b7-4733-bf87-d178d81a5fe4`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- TestFlight upload proof is package/delivery proof only. Project save/load
  behavior still requires direct app-session evidence when a new device repro is
  reported.
