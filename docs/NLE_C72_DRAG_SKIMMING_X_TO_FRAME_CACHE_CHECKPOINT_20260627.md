# NLE C72 Drag Skimming X-To-Frame Cache Checkpoint - 2026-06-27

## Scope

- Continue the Final Cut Pro-style drag skimming lane after C71 closed the
  runtime hot path gate.
- Route touch-widget pan frame calculation through the same layout-backed
  X-to-frame contract used by timeline scrub surfaces.
- Preserve existing touch sensitivity and visible editor UI/UX.

## Change

- `TimelineViewportLayout` now exposes `contentX(frame:totalFrames:)`, backed by
  `TimelineFrameXCoordinateCache` when the cache signature matches.
- `TimelineViewportLayout.viewportX(frame:totalFrames:)` now uses the same
  cached content coordinate path.
- `NLEDragSkimmingPolicy.translatedFrame(...)` converts drag translation into a
  content-space delta, then resolves the target frame through
  `TimelineViewportLayout.frame(atViewportX:totalFrames:)`.
- `TimelineTrackpadView` touch-widget pan now calls the policy helper instead
  of duplicating frame-delta math locally.

## Connected iPad Regression Proof

- device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- app version/build: `01.00.18 (74)`
- beta proof log:
  `ios/Reports/BetaDeviceTest/20260627T055629Z/beta-device-test.jsonl`
- automation latest log:
  `ios/Reports/Automation/20260627-145754-ipad-beta-device-test-c72-drag-cache-regression-latest.jsonl`
- automation input log:
  `ios/Reports/Automation/20260627-145754-ipad-beta-device-test-c72-drag-cache-regression-input.jsonl`
- analyzer output:
  `ios/Reports/Automation/20260627-145754-ipad-beta-device-test-c72-drag-cache-regression-nle-analysis.txt`

## Result

- `failures=[]`
- `automation_session_id=0BAC06CD-A18D-4FB0-8560-E92E7F9C480A`
- `display_fps_max=120.0`
- `source_fps_max=30.0`
- `observer_fps_max=30.0`
- `display_observer_decoupled=true`
- `playback_sample_count=8`
- `render_packet_sample_count=17`
- `cpu_p95_percent=44.6`
- `frame_drop_count=0`
- `codec_route_record_count=4`
- `cache_rebuild_event_count=1`
- `playback_cache_rebuild_event_count=0`
- `swiftui_publish_event_count=0`

## Validation

- `git diff --check`
  - passed
- focused simulator tests:
  - `NLEDragSkimmingPolicyTests`
  - `TimelineViewportLayoutTests`
  - `TimelineViewportStateTests`
  - `TimelineScrubSeekCoalescerTests`
  - `ContentViewModelTests/timelineDragSkimmingLogsPreviewAndSeekWithoutDocumentMutation`
  - passed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ios/Scripts/run_beta_device_test.sh`
  - completed
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E DEVICE_LABEL=ipad-beta-device-test-c72-drag-cache-regression ANALYZE_NLE_TIMELINE_LOG=1 NLE_ANALYZER_ARGS="--require-fresh --min-playback-samples 5 --min-render-packet-samples 5 --min-display-fps 120 --require-observer-source-bound --require-display-observer-decoupled --require-codec-route --require-static-dynamic-render-evidence --max-cpu-p95 65 --require-frame-drop-evidence --max-frame-drop-count 0 --require-cache-rebuild-counter-evidence --max-cache-rebuild-events 1 --max-playback-cache-rebuild-events 0 --require-swiftui-publish-counter-evidence --max-swiftui-publish-events 0" ios/Scripts/collect_device_automation_log.sh`
  - passed with analyzer `failures=[]`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Release -destination 'generic/platform=iOS' build -quiet`
  - passed with the existing `appStoreReceiptURL` deprecation warning

## Proof Boundary

- C72 proves the touch-widget pan calculation is routed through the shared
  layout reverse lookup and does not regress the C71 app-container playback
  gate.
- This checkpoint does not yet prove manual drag visual behavior on iPad video
  capture, cut-boundary candidate snapping, or the AV1/software-codec lane.
