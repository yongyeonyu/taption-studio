# RELEASE v01.00.12

Release date: 2026-06-21
Phase: IOS_EDITOR_RELEASE_V01_00_12
Base branch: `main`
Immediately previous release: `v01.00.11`
Release app version: `01.00.12`
Document version: `01.00.12-ios`
TestFlight build number: `47`

## Summary

v01.00.12 is the iPad editor keyboard-hide stabilization release after the
June 21 connected-iPad log pass. The public product scope remains iPad
landscape plus iPad portrait integrated edit mode. This batch keeps edit-mode
keyboard retention for navigation, but blocks stale retention and focus shields
while an explicit software-keyboard hide is in progress.

## Highlights

- **Explicit keyboard hide ownership**:
  - Prevents keyboard-retention input from arming, keeping active, or claiming
    first responder while an explicit keyboard hide request is pending.
  - Prevents preserving-cancel paths from reintroducing focus-acquisition
    shields during the same hide intent.

- **Keyboard frame dismissal policy**:
  - Treats keyboard hide notifications as collapsed-height dismissal decisions,
    so stale focused-text flags do not keep edit mode alive after the software
    keyboard hide key is tapped.
  - Keeps locked editing preservation available for keyboard navigation paths
    that are not explicit hide requests.

- **Regression proof**:
  - Adds focused tests for retention reactivation blocking, preserving-cancel
    shield blocking, and collapsed-height hide dismissal with stale focus flags.

## Verification

- `git diff --check`
- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TaptionTests -only-testing:TaptionTests/EditorTextInputNavigationControllerTests -only-testing:TaptionTests/KeyboardNavigationOverlayPolicyTests -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E Scripts/install_connected_device.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.12-47.xcarchive" ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
- `ARCHIVE_PATH="$PWD/Reports/Archives/Taption-01.00.12-47.xcarchive" EXPORT_PATH="$PWD/Reports/TestFlightExport/01.00.12-47" ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
- `IPA_PATH="$PWD/Reports/TestFlightExport/01.00.12-47/Taption.ipa" Scripts/upload_testflight.sh`

## Notes

- Public release scope remains `iPad landscape + iPad portrait integrated edit mode`.
- Beta/internal features remain gated.
- Connected iPad install and launch target device:
  `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`.
- App Store Connect accepted build `47` as `VALID` / `INTERNAL_ONLY`
  with delivery UUID `bd84107a-fd57-40da-bc25-ed33c6a199d2`.
