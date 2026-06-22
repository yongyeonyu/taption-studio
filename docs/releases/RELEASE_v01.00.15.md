# RELEASE v01.00.15

Release date: 2026-06-22
Phase: IOS_EDITOR_RELEASE_V01_00_15
Base branch: `main`
Immediately previous release: `v01.00.14`
Release app version: `01.00.15`
Document version: `01.00.15-ios`
TestFlight build number: `51`

## Summary

v01.00.15 build 51 is the performance, project-browser, source-layout,
last-edited-marker, and drag/video-info hotfix release for the Taption iPad
subtitle editor.

This release packages the latest managed Project browser work, playback/touch
performance-only optimizations, low-risk source/test layout split, local Taption
Agent Harness documentation/validation workflow, project last-edited marker
restore, video-info hit-testing repair, and the final drag context caching pass.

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
  - Adds `docs/AGENT_HARNESS.md` as Taption's clean-room project memory,
    planning, execution, review, and verified-completion router.
  - Adds `ios/Scripts/check_agent_harness.sh` for deterministic workflow
    wiring validation.

- **Build 51 hotfix batch**:
  - Project files persist and restore a red last-edited subtitle marker after
    reopening.
  - Video information popup hit-testing is restored by keeping player chrome
    controls above center-playback touch overlays.
  - Segment, selection, boundary, and diamond drag paths reuse cached frame
    ranges during active gestures to reduce repeated main-thread work.

## Verification

- `git diff --check`
- `cd ios && Scripts/check_agent_harness.sh`
- `cd ios && Scripts/validate_version.sh`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/ContentViewModelTests/localProjectRestoresLastEditedSubtitleMarkerAndClearsDisplayAfterSave -only-testing:TaptionTests/ContentViewModelTests/openingVideoInfoLogsCurrentMetadata -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/singleGapAttachmentIgnoresFarGapInterior -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/selectionMovePreviewDoesNotMutateModelOnChanged -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/segmentMoveRightFinishCommitsDisplayedCursorStart -only-testing:TaptionTests/ContentViewModelTests/diamondBoundaryAdjustmentMovesAttachedNeighborEdges -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests/restoredLastEditedSegmentUsesRedMarkerStrokeWithoutSelectedFill -quiet`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/singleGapAttachmentIgnoresFarGapInterior -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests/selectionMovePreviewDoesNotMutateModelOnChanged -only-testing:TaptionTests/SegmentTimelineChromeStyleResolverTests/restoredLastEditedSegmentUsesRedMarkerStrokeWithoutSelectedFill -quiet`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-51.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `cd ios && ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.15-51.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.15-51" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `cd ios && IPA_PATH="$PWD/Reports/TestFlightExport/01.00.15-51/Taption.ipa" Scripts/upload_testflight.sh`
- App Store Connect result: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
  `BUNDLE-VERSION: 51`, `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
  `05fc4e8f-cb64-45b0-a7a5-1e884a8d3edf`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- TestFlight upload proof is package/delivery proof only. Playback, project
  restore, touch smoothness, and edit-mode behavior still require direct app
  session evidence when a new device repro is reported.
