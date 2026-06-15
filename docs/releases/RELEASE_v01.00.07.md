# RELEASE v01.00.07

Release date: 2026-06-15
Phase: IOS_EDITOR_RELEASE_V01_00_07
Base branch: `main`
Immediately previous release: `v01.00.06`
Release app version: `01.00.07`
Document version: `01.00.07-ios`
TestFlight build number: `33`

## Summary

v01.00.07 hardens the iPad subtitle editor around three seams that were still
too fragile for release: AV1 import handling, unified subtitle/gap editing, and
single-gap boundary behavior. AV1 inputs now route through an explicit HEVC
transcode prompt instead of the removed software-playback path. The subtitle
side panel and segment editor now share one edit-mode flow with one four-way
floating pad, and gap rows stay in the same navigation chain as ordinary
subtitles. Single-gap close behavior was also tightened so silence-boundary
attachment remains reliable even when general magnet snapping is off.

## Highlights

- **AV1 import compatibility**:
  - Removed the unstable AV1 software-playback runtime path.
  - Added an import-time HEVC (H.265) transcode prompt for AV1 media and kept
    source geometry/frame-rate preservation in the transcode path.

- **Unified subtitle and gap editing**:
  - Routed subtitle panel editing into the same timeline segment-edit mode.
  - Standardized the floating keyboard navigation overlay to one shared
    up/down/left/right pad.
  - Kept gap rows in the edit/focus chain so silence rows behave like ordinary
    editable neighbors.

- **Silence-gap movement hardening**:
  - Preserved single-gap boundary attachment even when general magnet snapping
    is disabled.
  - Removed stale overwrite expectations where a one-gap close should snap to
    the silence boundary instead of deleting the next subtitle.
  - Restored generated-gap delete behavior so deleting a timeline-only silence
    row resolves through neighboring subtitles instead of silently doing
    nothing.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -parallel-testing-enabled NO -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/SubtitleEditorTapGesturePolicyTests -only-testing:TaptionTests/TimelineTrackpadEditTargetTests -only-testing:TaptionTests/ContentViewModelTests -parallel-testing-enabled NO -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
