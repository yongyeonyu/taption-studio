# NLE C71 Runtime Hot Path Final Gate Checkpoint - 2026-06-27

## Scope

- Close the real-device runtime hot path gate using the beta-only app-container
  playback workload runner.
- Preserve the `v01.00.15` visible editor UI/UX contract and iPad Pro 120Hz
  visual cadence.
- Keep the beta runner out of Release behavior while proving the current
  Release code path still builds.

## Change

- `TimelineViewportCanvas` now avoids writing `localPlayheadFrame` on every
  lightweight playback tick while playback-centered interpolation is active.
- Frame-X cache resolution now skips placeholder geometry when
  `totalFrames <= 1`.
- Subtitle static render diagnostics now skip empty/placeholder surfaces, so the
  rebuild budget records the first real render surface instead of app-launch
  placeholder churn.

## Connected iPad Proof

- device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- app version/build: `01.00.18 (74)`
- beta proof log:
  `ios/Reports/BetaDeviceTest/20260627T054537Z/beta-device-test.jsonl`
- automation latest log:
  `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-latest.jsonl`
- automation input log:
  `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-input.jsonl`
- analyzer output:
  `ios/Reports/Automation/20260627-144701-ipad-beta-device-test-c71-nle-analysis.txt`

## Result

- `failures=[]`
- `automation_session_id=91A23E75-5E3D-4885-A3B6-4B7A9BD302E4`
- `display_fps_max=120.0`
- `source_fps_max=30.0`
- `observer_fps_max=30.0`
- `display_observer_decoupled=true`
- `playback_sample_count=8`
- `render_packet_sample_count=17`
- `cpu_p95_percent=43.1`
- `frame_drop_count=0`
- `codec_route_record_count=4`
- `cache_rebuild_event_count=1`
- `playback_cache_rebuild_event_count=0`
- `swiftui_publish_event_count=0`
- `static_dynamic_render_failure_count=0`

## Validation

- `git diff --check`
  - passed
- `python3 ios/Scripts/test_analyze_device_timeline_log.py`
  - `21` tests passed
- focused simulator tests:
  - `TimelinePlaybackRenderClockPublishPolicyTests`
  - `TimelineViewportLayoutTests`
  - `PlaybackPerformanceMonitorTests`
  - `TimelineRenderSurfaceStaticCacheTests`
  - passed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_beta_device_test.sh`
  - completed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-beta-device-test-c71 ANALYZE_NLE_TIMELINE_LOG=1 NLE_ANALYZER_ARGS="--require-fresh --min-playback-samples 5 --min-render-packet-samples 5 --min-display-fps 120 --require-observer-source-bound --require-display-observer-decoupled --require-codec-route --require-static-dynamic-render-evidence --max-cpu-p95 65 --require-frame-drop-evidence --max-frame-drop-count 0 --require-cache-rebuild-counter-evidence --max-cache-rebuild-events 1 --max-playback-cache-rebuild-events 0 --require-swiftui-publish-counter-evidence --max-swiftui-publish-events 0" ios/Scripts/collect_device_automation_log.sh`
  - passed with analyzer `failures=[]`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`
  - passed with the existing `appStoreReceiptURL` deprecation warning

## Proof Boundary

- C71 closes the runtime hot path analyzer gate for the current app-container
  playback workload.
- This checkpoint does not close the remaining NLE drag-skimming, cut-boundary
  candidate, AV1/software-codec, or manual visual-proof lanes.
