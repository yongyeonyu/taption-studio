# RELEASE v00.00.09

Release date: 2026-06-08
Phase: IOS_EDITOR_RELEASE_v00_00_09
Base branch: `main`
Immediately previous release: `v00.00.07`
Release app version: `00.00.09`
Document version: `00.00.09-ios`
TestFlight build number: `21`

## Summary

v00.00.09 represents the current release candidate on `main`, incorporating critical memory leak resolutions, AVFoundation async/await modernizations, and UI architecture refactoring.

## Highlights

- **Memory Leak Fixes**:
  - Prevented a permanent retention cycle in `VolumeSliderWindowOverlayManager` by setting callback closures to `nil` in `uninstall()`.
  - Added a `deinit` block to `VideoPlaybackUXController` to unregister `playbackEndObserver` from `NotificationCenter.default`.
- **AVFoundation Asynchronous Refactoring**:
  - Replaced legacy synchronous calls (`tracks(withMediaType:)`, `.duration`) with modern Swift Concurrency APIs (`load(.tracks)`, `load(.duration)`) across export, renderer, and voice recorder pipelines.
- **Timeline Prop Drilling Resolution**:
  - Grouped loose parameters into `TimelinePresentationContext` and `TimelineInteractionCallbacks` to modularize timeline-related subviews.
- **Notion Help Integration**:
  - Replaced local text help slides with an in-app browser (`SafariView` wrapping `SFSafariViewController`) pointing to the public Notion documentation.
- **High-Tier Performance Profiles**:
  - Tuned preferred forward buffer to 0 seconds, waveform extraction density to 120 points/second, and zeroed load latency for M1/M2/M4 iPads.
- **Timeline Extraction**:
  - Isolated `TimelineRulerView` and `DetailedWaveformView` into standalone components.
- **UIKit Window-Level Gesture Route**:
  - Bypassed SwiftUI hosting view gesture blockages on volume sliders by dispatching events directly from a window-level transparent view.

## Verification

- `Scripts/validate_version.sh`
- `xcodebuild -project taption.xcodeproj -scheme Taption -destination "platform=iOS Simulator,id=60F69E19-0AAF-47A5-A631-F77444374402" test`
