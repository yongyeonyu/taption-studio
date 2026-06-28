# NLE C67 Cache Warmup Reduction Checkpoint - 2026-06-27

## Scope

- Remove placeholder-geometry frame-X cache churn found by C66.
- Keep visible UI/UX unchanged.
- Reinstall current build on the connected iPad and collect app-container logs.

## Result

Connected-device install and launch succeeded:

- device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- app version/build: `01.00.18 (74)`
- latest log:
  `ios/Reports/Automation/20260627-140426-ipad-nle-cache-warmup-reduced-latest.jsonl`
- input log:
  `ios/Reports/Automation/20260627-140426-ipad-nle-cache-warmup-reduced-input.jsonl`
- analyzer output:
  `ios/Reports/Automation/20260627-140426-ipad-nle-cache-warmup-reduced-nle-analysis.txt`

Improved current-head launch evidence:

- `automation_session_id=06AB10A6-6600-4648-8709-B9154BE3D965`
- `display_fps_max=120.0`
- `source_fps_max=30.0`
- `observer_fps_max=30.0`
- `display_observer_decoupled=true`
- `cache_rebuild_event_count=1`
- `cache_rebuild_event_counts_by_surface={subtitle_frame_track: 1}`
- `playback_cache_rebuild_event_count=0`
- `render_packet_sample_count=2`

The prior cache-budget failure disappeared. The analyzer no longer reports:

- `cache_rebuild_events too high`

Remaining failures:

- playback workload missing samples: `0 < 5`
- render packet evidence missing samples: `2 < 5`
- CPU p95 unavailable for this launch-only proof
- frame-drop counter evidence missing
- full codec-route evidence missing
- SwiftUI publish counter evidence missing

## Implementation

- `TimelineViewportCanvas` no longer resolves the frame-X cache while SwiftUI
  is still reporting placeholder width (`<= 1`).
- idle first-render frame-X cache construction is not logged as rebuild churn.
- later signature changes and any playing-path cache rebuilds are still logged.

## Validation

- `git diff --check`
  - passed
- `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - `21` tests passed
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/TimelineViewportLayoutTests -quiet`
  - passed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/install_connected_device.sh`
  - install and launch succeeded
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-nle-cache-warmup-reduced ANALYZE_NLE_TIMELINE_LOG=1 Scripts/collect_device_automation_log.sh`
  - log collection succeeded
  - analyzer exit code `5`, expected because this was not a playback workload proof

## Proof Boundary

C67 proves the launch warmup cache rebuild budget is reduced on the connected
iPad. It does not prove the final NLE runtime gate because no playback workload
was present. The next proof must drive actual playback/scrub interaction and
restore CPU, frame-drop, codec-route, render-packet, and SwiftUI publish
evidence in that same session.
