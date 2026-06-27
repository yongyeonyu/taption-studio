# NLE C66 Cache Owner Diagnostics Checkpoint - 2026-06-27

## Scope

- Reinstall and launch current `HEAD` on the connected iPad.
- Collect fresh app-container automation and input logs.
- Restore owner-level diagnostics for frame-X cache rebuilds by timeline
  surface.
- Keep runtime UI/UX unchanged.

## Result

Connected-device install and launch succeeded:

- device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- app version/build: `01.00.18 (74)`
- latest log:
  `ios/Reports/Automation/20260627-135834-ipad-nle-cache-owner-diagnostics-latest.jsonl`
- input log:
  `ios/Reports/Automation/20260627-135834-ipad-nle-cache-owner-diagnostics-input.jsonl`
- analyzer output:
  `ios/Reports/Automation/20260627-135834-ipad-nle-cache-owner-diagnostics-nle-analysis.txt`

Strict analyzer still failed, but the current failure is now better scoped:

- `automation_session_id=09E356A6-4D7C-4C14-9D81-71D68B39D084`
- `display_fps_max=120.0`
- `source_fps_max=30.0`
- `observer_fps_max=30.0`
- `display_observer_decoupled=true`
- `cache_rebuild_event_count=5`
- `cache_rebuild_event_counts_by_surface={subtitle_frame_track: 3, waveform_panel: 2}`
- `playback_cache_rebuild_event_count=0`
- `render_packet_sample_count=1`

Remaining failures:

- playback workload missing samples: `0 < 5`
- render packet evidence missing samples: `1 < 5`
- CPU p95 unavailable for this launch-only proof
- frame-drop counter evidence missing
- full codec-route evidence missing
- cache rebuild events still exceed the final budget: `5 > 1`
- SwiftUI publish counter evidence missing

## Implementation

- `TimelineViewportCanvas` now includes `surface_role` and rebuild `reason` in
  frame-X cache rebuild diagnostics.
- `SubtitleFrameTrackView` reports `subtitle_frame_track`.
- `WaveformPanelView` reports `waveform_panel`.
- subtitle static surface and render packet diagnostics include `surface_role`.
- `analyze_device_timeline_log.py` scopes input-log session validation to
  records after the latest launch, so old input sessions do not create false
  mismatches.

## Validation

- `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - `21` tests passed
- `cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/TimelineRenderSurfaceStaticCacheTests -only-testing:TaptionTests/TimelineViewportLayoutTests -quiet`
  - passed
- `git diff --check`
  - passed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/install_connected_device.sh`
  - install and launch succeeded
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-nle-cache-owner-diagnostics ANALYZE_NLE_TIMELINE_LOG=1 Scripts/collect_device_automation_log.sh`
  - log collection succeeded
  - analyzer exit code `5`, expected for this negative launch-only proof

## Proof Boundary

C66 is not NLE completion proof. It proves current app-container log collection
and diagnostics owner attribution on iPad. The next implementation target is to
remove the launch/playback rebuild causes in `subtitle_frame_track` and
`waveform_panel`, then rerun a real playback workload proof.
