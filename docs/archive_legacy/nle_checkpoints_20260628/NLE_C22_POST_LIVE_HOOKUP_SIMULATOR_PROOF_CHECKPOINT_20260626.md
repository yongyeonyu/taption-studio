# NLE C22 Post Live-Hookup Simulator Proof Checkpoint

Date: 2026-06-26

## Purpose

Validate the C19/C20 frame-to-X live hookup on both current iPad simulator
sizes before waiting for real-device proof. This checkpoint does not replace
connected-iPad playback, 120Hz, CPU, blur/jitter, keyboard, or AV1 proof.

## Scope

- `TimelineViewportCanvas` keeps its non-publishing frame-X cache owner.
- `TimelineViewportLayout.make` continues to accept the retained cache without
  geometry drift.
- Playback clock, static render cache, ruler cache, waveform cache, viewport
  state, and performance monitor owner tests stay green on 11-inch and
  13-inch simulator destinations.

## Validation

- Static/version guards:
  - `git diff --check`
  - `cd ios && Scripts/validate_version.sh`
- 11-inch owner-suite:
  - destination: `iPad Air 11-inch (M4)`
  - log: `ios/Reports/Logs/nle-c22-11inch-post-live-hookup-owner-suite.log`
- 13-inch owner-suite:
  - destination: `iPad Air 13-inch (M4)`
  - log: `ios/Reports/Logs/nle-c22-13inch-post-live-hookup-owner-suite.log`
- Generic iOS build:
  - log: `ios/Reports/Logs/nle-c22-generic-ios-build.log`

Focused suites:

- `TaptionTests/PlaybackRefreshClockTests`
- `TaptionTests/VideoPlaybackUXControllerTests`
- `TaptionTests/PlaybackPerformanceMonitorTests`
- `TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests`
- `TaptionTests/TimelineRenderSurfaceStaticCacheTests`
- `TaptionTests/TimelineViewportLayoutTests`
- `TaptionTests/TimelineViewportStateTests`
- `TaptionTests/TimelineRulerRenderDataCacheTests`
- `TaptionTests/WaveformColumnRenderCacheTests`
- `TaptionTests/WaveformSpeechOverlayMergeCacheTests`

## Result

Passed on both simulator sizes and generic iOS build.

## Still Open

- Connected iPad/iCloud log proof for:
  - `source_fps`, `observer_fps`, and display cadence separation
  - CPU p95/frame-drop improvement versus the broken build 73 range
  - playhead tail and subtitle top-border blur/jitter
  - keyboard/text focus churn during edit-mode playback
  - SwiftUI publish budget, static cache rebuild budget, and
    `timeline_frame_x_cache_rebuild` budget
  - AV1 -> HEVC route behavior on representative long media

## Verdict

C22 closes the non-device post-hookup simulator proof gate. It intentionally
keeps the NLE completion gate open until current real iPad evidence exists.
