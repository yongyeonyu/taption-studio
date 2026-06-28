# RELEASE v00.00.04

Release date: 2026-06-04
Phase: IOS_EDITOR_RELEASE_v00_00_04
Base branch: `main`
Immediately previous release: `v00.00.03`
Release app version: `00.00.04`
Document version: `00.00.04-ios`
TestFlight build number: `4`

## Summary

v00.00.04 is the current Taption release checkpoint on `main`.

## Highlights

- Keeps the current waveform-duration sync path aligned with `videoState.durationFrameTime` and re-verifies the focused waveform owner tests.
- Preserves the current LumaFusion background-padding fix and adds a regression test so the generated rounded background does not collapse back onto the text.
- Aligns Xcode, Info.plist, scripts, and release metadata on `00.00.04` / build `4`.
- Normalizes the on-device display name and App Store submission display name to `taption`.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,id=7D0B504B-79C5-47AA-BD20-00E0CD68E5D9' -only-testing:TaptionTests/WaveformVisibleRegionLayoutTests -only-testing:TaptionTests/TimelinePlayerSyncTests`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build CODE_SIGNING_ALLOWED=NO`

## Remaining Risk

- App Store Connect app creation is still blocked on the store name `taption` already being in use, even though the new bundle ID `com.taption.app` is now registered in Apple Developer.
- AdMob currently contains both `Taption` and `taption` iOS apps; the live `GADApplicationIdentifier` still points to the `Taption` app ID until the console-side cleanup decision is made.
