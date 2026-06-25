# RELEASE v01.00.16

Release date: 2026-06-25
Phase: IOS_EDITOR_RELEASE_V01_00_16
Base branch: `main`
Immediately previous release: `v01.00.15`
Release app version: `01.00.16`
Document version: `01.00.16-ios`
TestFlight build number: `69`

## Summary

v01.00.16 build 69 is the current TestFlight checkpoint for the Metal timeline
stabilization and iPad edit-mode polish line after the v01.00.15
boundary-drag and keyboard-hide recovery line. It packages the build 68 app
baseline plus the rejected P2/P3 optimization evidence and release metadata
updates; no reverted candidate app logic remains in this build.

This release keeps Metal as the default timeline backend, preserves the SwiftUI
fallback path, and packages the latest iPad-proven fixes for subtitle segment
chrome clarity, playhead/scrub highlight synchronization, portrait edit-mode
touch-widget geometry, keyboard hide recovery, and trace-backed performance
diagnostics.

## Highlights

- **Metal timeline default path**
  - Keeps the timeline render backend on `metal` by default while preserving
    `AISS_TIMELINE_RENDER_BACKEND=swiftui` as the rollback path.
  - Adds frame/render trace diagnostics around packet invalidation, drawable
    skips, render cadence, and passive UI state so future iPad reports can be
    tied to concrete packet signatures.
  - Reduces repeated playback render work by caching stable subtitle segment
    primitives and keeping playhead-only updates on the dynamic path.

- **Subtitle chrome and handle clarity**
  - Pixel-aligns Metal subtitle boundary, arrow, diamond, playhead line, and
    tail geometry to reduce subpixel blur on Retina iPad displays.
  - Normalizes red resize/move preview stroke styling and keeps boundary chrome
    visible without relying on stale SwiftUI fallback overlays.
  - Refines lower diamond handle geometry so the bottom handle tracks the top
    handle shape more closely.

- **Scrub and edit-mode highlight synchronization**
  - Waveform/playhead scrub now keeps `selectedSubtitleID` synchronized during
    preview instead of clearing selection until the drag ends.
  - Global canvas playhead drag now live-syncs segment highlight during the
    drag while still deferring text focus transfer until release.
  - Timeline scrub sessions suppress stale editing-target visual highlight so
    the current playhead segment remains the single visible active segment.

- **Keyboard and portrait edit mode**
  - Explicit keyboard hide no longer loses to stale focus-preserve recovery when
    the user dismisses the software keyboard.
  - Portrait integrated edit mode lifts the playback transport away from the
    keyboard and extends the touch widget reach to the keyboard edge.
  - The portrait touch-widget bottom separator is rendered at the visible
    surface bottom even when the trackpad height is extended for keyboard
    integration.

- **Trace and device-log workflow**
  - Adds UI interaction, keyboard-hide, focus lifecycle, timeline input overlay,
    and Metal frame trace events for root-cause analysis.
  - The connected iPad automation-log collection path remains the primary proof
    surface for interaction regressions.

## Validation

- `git diff --check` passed.
- `cd ios && Scripts/validate_version.sh` passed with `Version OK:
  01.00.16`.
- Focused simulator tests passed on `iPad Air 11-inch (M4)` for version,
  timeline scrub highlight, deferred-selection compatibility, explicit
  keyboard-hide timeout, explicit keyboard-hide focus preservation, portrait
  touch-widget layout, and `TimelineRenderPacketTests`.
- Build 68 focused simulator tests passed on `iPad Air 11-inch (M4)` for
  `TimelineRenderPacketTests`, `SubtitleFrameTrackBlockCacheTests`, and
  `TimelineRenderPerformanceTuningTests`.
- Generic iOS build passed:
  `xcodebuild -project ios/taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`.
- TestFlight archive / export / upload passed:
  - archive: `ios/Reports/Archives/Taption-01.00.16-69.xcarchive`
  - export: `ios/Reports/TestFlightExport/01.00.16-69/Taption.ipa`
  - upload log: `ios/Reports/Logs/testflight-upload-01.00.16-69.log`
  - App Store Connect: `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`,
    `BUILD-AUDIENCE-TYPE: INTERNAL_ONLY`, delivery UUID
    `d919d7ee-8d38-4b46-b9a2-41b6a97cfbef`

## Notes

- TestFlight upload proof and App Store Connect processing status must stay
  separate from behavior proof. Connected iPad logs prove the observed session;
  TestFlight `VALID` only proves package ingestion.
- The first public release scope remains iPad landscape plus iPad portrait
  integrated edit mode. iPhone remains roadmap scope.
