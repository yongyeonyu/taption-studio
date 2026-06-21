# test_result.md

이 문서는 **최신 useful verification snapshot만** 남긴다. 오래된 상세 이력은
`Reports/Logs/`, `Reports/Snapshots/`, `docs/releases/`, git history에 맡긴다.

## Current Verification Snapshot

- date: `2026-06-22`
- branch: `codex/rollback-build46-20260621` before final `main` push
- release target: `01.00.14 build 49 project-management closeout`
- release commit: `Release 01.00.14 project management` (confirm hash with `git log -1`)
- release tag: `v01.00.14`
- TestFlight result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`, `BUNDLE-VERSION: 49`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`
- TestFlight delivery UUID: `f0c674e6-b0b7-4733-bf87-d178d81a5fe4`

## Focused Proof For This Release

- static diff check passed:
  `git diff --check`
- version validation passed:
  `cd ios && Scripts/validate_version.sh`
- focused simulator unit slice passed:
  `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/LocalAISSProjectStoreTests -only-testing:TaptionTests/RecentProjectStoreTests -only-testing:TaptionTests/ContentViewModelTests/continuingSRTExportDirectlySavesLoadedSRTFile -only-testing:TaptionTests/ContentViewModelTests/saveWithoutLoadedSRTCreatesManagedProjectFile -only-testing:TaptionTests/ContentViewModelTests/savingImportedAISSProjectAfterAdGateUpdatesOnlyFinalTrack -only-testing:TaptionTests/ContentViewModelTests/localProjectFolderEntriesAppearInRecentProjectsOnLaunch -only-testing:TaptionTests/AppUIStringsTests -quiet`
- generic iOS build passed:
  `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive / export / upload passed:
  `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.14-49.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.14-49.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.14-49" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.14-49/Taption.ipa" Scripts/upload_testflight.sh`

## Behavior Coverage

- Project menu:
  - `Project` appears beside File / Video entry points.
  - project-only picker uses `.aissproj` file types.
- Managed local project save:
  - normal Save creates or updates a managed `.aissproj` under
    `Documents/project/`.
  - editable `final.srt` is stored under the matching project assets folder.
  - managed project files are merged into Recent Projects on launch.
- Mixed Files / Photos restore:
  - Photos-backed media references preserve `photo_library_identifier` and
    `ph://` metadata for project restore.
- Save / playback recovery:
  - save/ad completion refreshes playback observation without auto-starting
    playback.

## Device / Runtime Notes

- TestFlight `VALID` is upload/package proof, not behavior proof.
- Any new project save/load, Photos restore, playback hitch, or editor sync
  repro still needs direct app-session evidence: latest iPad automation/input
  logs plus the user's artifact timestamp.

## Historical Pointers

- Detailed `01.00.14` release note: `docs/releases/RELEASE_v01.00.14.md`
- Previous edit-mode stabilization reference: `01.00.13 (48)`, archived in
  `docs/releases/RELEASE_v01.00.13.md` and git history.
