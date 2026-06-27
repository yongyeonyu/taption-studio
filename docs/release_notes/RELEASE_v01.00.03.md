# RELEASE v01.00.03

Release date: 2026-06-14
Phase: IOS_EDITOR_RELEASE_V01_00_03
Base branch: `main`
Immediately previous release: `v01.00.02`
Release app version: `01.00.03`
Document version: `01.00.03-ios`
TestFlight build number: `28`

## Summary

v01.00.03 is a release-hardening patch for the iPad editor. It includes the
latest code cleanup, version bump completion, and final polish for ad-banner
placeholder rendering behavior so transient banner text does not flash during
repaint states.

## Highlights

- **Version/Release Integrity**:
  - Synchronized `AppVersion.current`, Xcode `MARKETING_VERSION`, and
    `CURRENT_PROJECT_VERSION` (28) across app, tests, and release metadata.
  - Added release note checkpoint for `v01.00.03` with TestFlight build `28`.

- **Banner UX cleanup**:
  - Suppressed placeholder text in the top banner ad surface to avoid visible
    text artifacts during load/error blink states.

- **Ongoing hardening lane (continuation)**:
  - Preserved the current live queue fixes around subtitle movement, AV1
    software fallback, and keyboard/floating-control focus stability from the
    previous batch.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -quiet`
- Connected iPad install/build via `Scripts/install_connected_device.sh` and launch smoke validation.

