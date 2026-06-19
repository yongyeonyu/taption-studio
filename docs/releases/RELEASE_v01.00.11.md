# RELEASE v01.00.11

Release date: 2026-06-19
Phase: IOS_EDITOR_RELEASE_V01_00_11
Base branch: `main`
Immediately previous release: `v01.00.10`
Release app version: `01.00.11`
Document version: `01.00.11-ios`
TestFlight build number: `46`

## Summary

v01.00.11 is the iPad landscape-editing frame-lane and mode-policy closeout
release after the June 19 editor refactor pass. The public product scope
remains iPad landscape plus iPad portrait integrated edit mode. This batch
keeps the new frame-host lane scoped to `.landscapeEditing`, stabilizes
keyboard-dismiss recovery ownership, converges the landscape resize handle
path, and refreshes the app icon while preserving the requested
orange/purple/green palette.

## Highlights

- **Landscape editing frame-lane cleanup**:
  - Keeps the non-overlapping touchpad, timeline stack, subtitle editor,
    control-column, and video rail composition isolated to the
    `.landscapeEditing` path only.
  - Preserves timeline and subtitle-editor expansion when the landscape video
    rail is reduced, without widening the claim to a global frame-system
    rewrite across all modes.

- **Mode policy and keyboard recovery**:
  - Keeps `EditorUIMode` as a derived presentation enum rather than a stored
    editor state.
  - Restores software-keyboard dismiss recovery ownership to editor/keyboard
    policy seams so landscape normal recovery is decided by live focus and
    retention state instead of enum-local heuristics.

- **Landscape resize handle ownership**:
  - Converges the landscape-editing `ㄴ` handle to a single owner path and
    keeps video-width changes synchronized with the shared pad landscape layout
    preference.
  - Preserves the control-column width while timeline/editor surfaces reclaim
    space from the video rail.

- **App icon refresh**:
  - Updates the app icon assets using the latest requested visual while keeping
    the original orange, purple, and green palette intact.

## Verification

- `git diff --check`
- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/EditorFrameLayoutTests -only-testing:TaptionTests/EditorUIModeTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/EditorWidgetLayoutTests -only-testing:TaptionTests/TimelineTrackpadSurfaceLayoutTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeyboardHideDismissesEditMode -only-testing:TaptionUITests/TaptionUITests/testTimelineEditModeLandscapeKeepsZoomWidgetBesideVideoRail -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.11-46.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.11-46.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.11-46" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.11-46/Taption.ipa" Scripts/upload_testflight.sh`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- Connected iPad install and launch succeeded for device
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- App Store Connect accepted build `46` as `VALID` / `INTERNAL_ONLY`
  with delivery UUID `d7e8cf10-eca6-49ea-bd48-516d48285787`.
