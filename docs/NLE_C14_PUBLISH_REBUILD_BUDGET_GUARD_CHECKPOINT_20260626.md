# NLE C14 Publish / Rebuild Budget Guard Checkpoint - 2026-06-26

## Summary

This checkpoint locks the real-device analyzer against two false passes that
would make the NLE transition look faster while the actual UI still stutters:

- static timeline cache rebuild churn during playback;
- SwiftUI publish churn during playback.

## Change

`ios/Scripts/analyze_device_timeline_log.py` already exposed:

- `--max-cache-rebuild-events`
- `--max-swiftui-publish-events`

C14 adds focused tests proving those gates reject logs that contain playback
cache rebuild or SwiftUI publish churn.

## Validation

- Python compile:
  `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`
- Focused analyzer tests:
  `python3 ios/Scripts/test_analyze_device_timeline_log.py`
- Focused owner suite:
  `PlaybackRefreshClockTests`, `VideoPlaybackUXControllerTests`,
  `PlaybackPerformanceMonitorTests`,
  `TimelinePlaybackRenderClockPublishPolicyTests`,
  `TimelineRenderSurfaceStaticCacheTests`, `TimelineViewportLayoutTests`,
  `TimelineViewportStateTests`, `TimelineRulerRenderDataCacheTests`,
  `WaveformColumnRenderCacheTests`, and `WaveformSpeechOverlayMergeCacheTests`
  on `iPad Air 11-inch (M4)`.

## Proof Boundary

This checkpoint is a non-device guard. It does not prove the current iPad build
is smooth. It ensures the next iPad proof cannot pass if playback still rebuilds
static timeline caches or publishes high-frequency SwiftUI state changes.
