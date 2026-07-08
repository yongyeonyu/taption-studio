# NLE C89 Playhead Subtitle Measurement Bypass Checkpoint

Date: 2026-06-28

## Scope

- Owner files:
  - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/TaptionTests/UX/PlayheadVisualStateTests.swift`
- Goal: reduce playback-time SwiftUI layout churn at subtitle boundary crossings
  without changing the visible editor contract or lowering the 120Hz display path.

## Change

- Added `PlayheadSubtitleMeasurementPolicy`.
- `PlayheadSubtitleWidget` now installs its subtitle-width `GeometryReader` only
  while playback is not active.
- Playback keeps the last measured subtitle preview width, falling back to `80`
  before the first paused measurement.
- `TimelinePlayheadOverlayView` receives `isPlaying` from
  `EditorCanvasView+Widgets.swift` and passes it down to the unified playhead
  overlay.

## Historical Note

- This supersedes the 2026-06-23 rejected playhead subtitle width-measurement
  bypass experiment recorded in `docs/quality_validation/test_result.md`.
- The earlier experiment was not accepted because its proof showed frame drops.
  This checkpoint is accepted only with the current focused tests and connected
  iPad strict NLE analyzer proof below.

## Verification

- `git diff --check`
- `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -parallel-testing-enabled NO -only-testing:TaptionTests/PlayheadVisualStateTests -only-testing:TaptionTests/PlaybackPerformanceMonitorTests -only-testing:TaptionTests/TimelinePlaybackRenderClockPublishPolicyTests -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -quiet`
- `cd ios && python3 Scripts/test_analyze_device_timeline_log.py`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
- Connected iPad changed-feature proof:
  - `ios/Reports/BetaDeviceTest/playhead-measurement-bypass-device/changed-feature-device-validation-manifest.json`
  - selected plans: `basic_features`, `editor_workflow`, `nle_playback`
  - result: all selected plans passed.
- Connected iPad strict NLE proof:
  - `ios/Reports/BetaDeviceTest/playhead-measurement-bypass-strict-nle/nle-device-timeline-analysis.txt`
  - `display_fps_max=120.0`
  - `source_fps_max=30.0`
  - `observer_fps_max=30.0`
  - `display_observer_decoupled=true`
  - `failures=[]`
  - `playback_sample_count=4`
  - `render_packet_sample_count=9`
  - `cpu_p95_percent=47.8`
  - `frame_drop_count=0`
  - `cache_rebuild_event_count=1`
  - `playback_cache_rebuild_event_count=0`
  - `swiftui_publish_event_count=0`

## Remaining Risk

- This checkpoint proves the current Taption beta-device workload and strict
  analyzer gate. It does not by itself prove every future dense-boundary clip,
  magnetic-snap on/off combination, or long-form media workload.
- `subtitle-boundary playback hitch / NLE structure` remains live until broader
  dense-boundary and snap on/off coverage is repeated against representative
  clips.
