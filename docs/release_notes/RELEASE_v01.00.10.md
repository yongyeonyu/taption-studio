# RELEASE v01.00.10

Release date: 2026-06-18
Phase: IOS_EDITOR_RELEASE_V01_00_10
Base branch: `main`
Immediately previous release: `v01.00.09`
Release app version: `01.00.10`
Document version: `01.00.10-ios`
TestFlight build number: `45`

## Summary

v01.00.10 is the iPad subtitle-editing interaction hardening release after the
June 17-18 physical-device log pass. The public product scope remains iPad
landscape plus iPad portrait integrated edit mode. This batch focuses on the
keyboard hide intent, fast subtitle navigation, edit-mode playback controls, and
touch-widget/video-player geometry that were exercised on the connected iPad.

## Highlights

- **Keyboard hide intent hardening**:
  - Treats the iPad software-keyboard hide button as a first-class explicit
    editing-exit intent, even when the first notification lands during a focus
    transfer window.
  - Separates blocking focus acquisition from an already settled focused text
    input, so a stale focus shield no longer forces repeated hide presses.
  - Suppresses deferred focus retry, same-segment refocus, and orphan keyboard
    frame resurrection after an explicit hide.

- **Edit-mode navigation and focus stability**:
  - Keeps fast next/previous subtitle navigation keyboard-safe while preserving
    the user-requested one-tap keyboard dismissal behavior.
  - Logs explicit hide queue/consume and refocus-suppression state so future
    iPad logs can distinguish user hide from UIKit navigation churn.

- **Edit-mode playback and layout**:
  - Keeps the main playback widget visible in edit mode.
  - Locks the landscape playback transport directly above the software keyboard.
  - Allows the video player tap-to-play/pause gesture in edit mode while keeping
    keyboard-preserving touches constrained to the actual video rect.
  - Tightens keyboard editing layout so subtitle rows do not collide with the
    bottom menu under crowded keyboard geometry.

- **Touch-widget UI follow-up**:
  - Preserves the expanded trackpad/special-button surfaces and unified dot
    pattern behavior from the connected-iPad UI pass.

## Verification

- `git diff --check`
- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -only-testing:TaptionTests/SubtitleEditModeCoordinatorTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -packageAuthorizationProvider netrc -only-testing:TaptionTests/EditorWidgetLayoutTests -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' -packageAuthorizationProvider netrc build -quiet`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.10-45.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.10-45.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.10-45" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.10-45/Taption.ipa" Scripts/upload_testflight.sh`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- App Store Connect accepted build `45` as `VALID` / `INTERNAL_ONLY`
  with delivery UUID `1e2f9233-0180-4972-8aeb-eb2a9afefb32`.
