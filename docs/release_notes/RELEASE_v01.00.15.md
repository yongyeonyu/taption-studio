# RELEASE v01.00.15

Release date: 2026-06-22
Phase: IOS_EDITOR_RELEASE_V01_00_15
Base branch: `main`
Immediately previous release: `v01.00.14`
Release app version: `01.00.15`
Document version: `01.00.15-ios`
TestFlight build number: `50`

## Summary

v01.00.15 is the performance, project-browser, source-layout, and agent-harness
closeout release for the Taption iPad subtitle editor.

This release packages the latest managed Project browser work, playback/touch
performance-only optimizations, low-risk source/test layout split, and the local
Taption Agent Harness documentation/validation workflow.

## Highlights

- **Managed Project browser**:
  - Main `Project` opens the app-managed project list instead of immediately
    opening an external file picker.
  - External `.aissproj` import remains available as a secondary action inside
    the managed browser.

- **Touch and playback smoothness**:
  - Trackpad touch-point visual publishes are coalesced on the main run loop
    while gesture callbacks remain immediate.
  - Playback refresh clock avoids duplicate anchor resets that can create
    interpolation jitter.
  - Playhead snap candidate lookup uses a cached nearest-boundary index.

- **Large media and VAD preparation**:
  - Offline speech-region extraction reserves duration-based buffers before
    appending energy and detected segment data.

- **Source layout and test ownership**:
  - Low-risk edit/normal/mode/orientation owners now live under explicit
    folders such as `UI/Release/EditMode`, `UI/Release/NormalMode`,
    `UI/Release/Mode`, and `UX/Common/Orientation`.
  - Large test files were split so source/test files stay under the 2,000-line
    ceiling for this batch.

- **Agent Harness**:
  - Adds `docs/workflow_operations/AGENT_HARNESS.md` as Taption's clean-room project memory,
    planning, execution, review, and verified-completion router.
  - Adds `ios/Scripts/check_agent_harness.sh` for deterministic workflow
    wiring validation.

## Verification

- `git diff --check`
- `cd ios && Scripts/check_agent_harness.sh`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 13-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/ContentViewModelTests/projectButtonOpensManagedProjectBrowserWithoutFileImporter -only-testing:TaptionTests/ContentViewModelTests/projectPickerUsesProjectOnlySingleSelectionMode -only-testing:TaptionTests/AppUIStringsTests/representativeUserFacingStringsRemainAscii -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-50.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-50.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-50" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-50/Taption.ipa" Scripts/upload_testflight.sh`
- App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
  `BUNDLE-VERSION: 50`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
  `e1cd0cb8-baa5-4f8a-9c8b-bc936c536d63`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- TestFlight upload proof is package/delivery proof only. Playback, project
  restore, touch smoothness, and edit-mode behavior still require direct app
  session evidence when a new device repro is reported.
