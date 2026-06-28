# RELEASE v01.00.05

Release date: 2026-06-14
Phase: IOS_EDITOR_RELEASE_V01_00_05
Base branch: `main`
Immediately previous release: `v01.00.04`
Release app version: `01.00.05`
Document version: `01.00.05-ios`
TestFlight build number: `30`

## Summary

v01.00.05 is a release-hardening patch for subtitle movement and single-gap
boundary editing on the iPad timeline. It keeps the visible red insertion guide,
the release commit target, and the final subtitle ordering on the same frame
source of truth.

## Highlights

- **Subtitle move commit lockstep**:
  - `singleEdgeMove` release now commits to the visible insertion cursor frame
    instead of recalculating from the raw finger frame.
  - This prevents leftward moves from skipping one subtitle beyond the guide.

- **Single-gap close popup suppression**:
  - `[subtitle][silence gap][subtitle]` boundary drags now snap to the far gap
    boundary when magnet snapping is enabled.
  - Explicit gap-row drags are stopped before the merge / overwrite proposal
    resolver strips gap rows, so gap-close gestures no longer open the popup.
  - Magnet-off behavior remains unchanged and does not force single-gap attach.

- **Version/Release integrity**:
  - Synchronized `AppVersion.current`, Xcode `MARKETING_VERSION`, and
    `CURRENT_PROJECT_VERSION` (30) across app, tests, and release metadata.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleFrameTrackGestureManagerTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -quiet`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/SubtitleTimelineRowsTests -quiet`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected iPad build/install/launch proof is recorded in `Reports/Logs/device-*.log`.
