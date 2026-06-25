# RELEASE v01.00.17

Release date: 2026-06-25
Phase: IOS_EDITOR_RELEASE_V01_00_17
Base branch: `main`
Immediately previous release: `v01.00.16`
Release app version: `01.00.17`
Document version: `01.00.17-ios`
TestFlight build number: `71`

## Summary

v01.00.17 build 71 is the TestFlight checkpoint for restoring the subtitle
timeline visual contract while keeping the Metal timeline backend active.

This release keeps Metal for the dense timeline surface work, but moves subtitle
segment fill, border chrome, resize dashes, move guides, and the subtitle-track
playhead tail back to a 2D renderer path so the iPad editing surface matches the
sharp 01.00.15-style behavior.

## Highlights

- **Hybrid timeline ownership**
  - Keeps `metal` as the default timeline backend.
  - Adds an explicit subtitle-track 2D renderer policy for the default Metal
    fallback path.
  - Leaves full Metal subtitle chrome as a candidate path only.

- **Subtitle segment clarity**
  - Draws subtitle segment fill and stroke through the 2D Canvas path instead
    of duplicating Metal segment primitives.
  - Pre-composites subtitle segment fill over the panel background so the
    segment body is rendered as a solid, non-blurred interior.
  - Restores dense red resize dash styling with the `[4, 3]` dash contract and
    2pt stroke width.

- **Editing guide visibility**
  - Restores the red segment-move boundary guide on the Metal default path.
  - Moves the subtitle-track playhead tail out of Metal primitive rendering and
    back to the 2D overlay path.
  - Adds timeline diagnostics for subtitle 2D renderer ownership and Metal
    subtitle primitive ownership.

## Validation

- `git diff --check` passed.
- Focused unit tests passed on `iPad Air 11-inch (M4)`:
  - `TimelineRenderPerformanceTuningTests`
  - `TimelineRenderPacketTests`
  - `SegmentTimelineChromeStyleResolverTests`
- Generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- Focused simulator UI smoke passed on `iPad Air 11-inch (M4)`:
  - `TaptionUITests/testTimelineRenderBackendDiagnosticDefaultsToMetalFallbackChrome`
- TestFlight archive / export / upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.17-71.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.17-71/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.17-71.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
    `9690dd88-f21c-4157-ad58-2fe100631658`

## Notes

- The connected iPad and iPhone were visible but unavailable during local proof,
  so build 71 does not include fresh physical install or screenshot proof.
- Owner will install the TestFlight build and upload iCloud logs for behavior
  proof.
