# RELEASE v01.00.02

Release date: 2026-06-13
Phase: IOS_EDITOR_RELEASE_v01_00_02
Base branch: `main`
Immediately previous release: `v01.00.01`
Release app version: `01.00.02`
Document version: `01.00.02-ios`
TestFlight build number: `27`

## Summary

v01.00.02 is a release-hardening patch for the iPad editor. It packages the
latest AV1 preview fixes, subtitle segment move-mode cleanup, keyboard/floating
button focus stability, and export-renderer memory pressure reduction into the
next TestFlight build.

## Highlights

- **AV1 Preview / Scrubbing**:
  - Keeps AV1 preview on the original media path and refreshes SwiftVLC-backed
    exact seeks during timeline scrub and frame-jump preview.
- **Subtitle Segment Move Mode**:
  - Uses fixed-duration whole-segment movement when a subtitle is attached to at
    least one real subtitle boundary.
  - Keeps silence-surrounded subtitle rows on normal trim/grow behavior instead
    of entering whole-segment move mode.
  - Consolidates timeline drag ownership into a single drag-session state.
- **Keyboard / Floating Controls**:
  - Shares timeline and subtitle-editor focus-loss handling through one code
    path so floating navigation does not diverge between editor modes.
  - Preserves the timeline subtitle segment lift directly above the iPad
    software keyboard.
- **Export Renderer Memory**:
  - Adds targeted autorelease boundaries around subtitle overlay rendering.
  - Avoids per-frame CGContext creation for blank subtitle-only export frames.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleVideoExportRendererTests -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- TestFlight archive/export/upload to be executed for build `27`.
