# RELEASE v01.00.13

Release date: 2026-06-22
Phase: IOS_EDITOR_RELEASE_V01_00_13
Base branch: `main`
Immediately previous release: `v01.00.12`
Release app version: `01.00.13`
Document version: `01.00.13-ios`
TestFlight build number: `48`

## Summary

v01.00.13 is the iPad subtitle-editor stabilization release for the latest
edit-mode playback, playhead-follow, keyboard-retention, overwrite popup, and
app-icon polish pass. The public product scope remains iPad landscape plus iPad
portrait integrated edit mode.

## Highlights

- **Edit-mode keyboard and focus retention**:
  - Preserves timeline text-editing ownership while playhead-driven subtitle
    selection changes.
  - Keeps playback target sync from tearing down the active edit session.
  - Adds trace coverage for keyboard hide, focus transfer, and playback/edit
    cursor routing.

- **Popup and boundary interaction cleanup**:
  - Keeps touch-widget popup placement above the software keyboard.
  - Maintains focused tests around merge/overwrite popup placement and action
    menu behavior.

- **App icon refresh**:
  - Applies the selected flat 2D capsule stack direction with a dark blue-black
    background and solid darker capsule outlines.

## Verification

- `git diff --check`
- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/SubtitleMergeProposalActionMenuStateTests -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.13-48.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.13-48.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.13-48" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.13-48/Taption.ipa" Scripts/upload_testflight.sh`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- Build `48` is selected to follow the existing local `01.00.12-47`
  archive/export record and avoid TestFlight duplicate-build drift.
