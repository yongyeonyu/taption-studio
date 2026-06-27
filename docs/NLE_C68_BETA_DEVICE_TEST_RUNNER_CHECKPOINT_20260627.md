# NLE C68 Beta Device Test Runner Checkpoint

Date: 2026-06-27

## Scope

- Added a beta/debug-only on-device test runner under `ios/Taption/test`.
- Added `Scripts/run_beta_device_test.sh` to install/launch a connected iPad with
  remote environment variables, copy test media into `Documents/test`, and pull
  a JSONL proof log from the app container.
- Current default plan: `nle_playback`.

## Evidence

- Device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- Proof report:
  `ios/Reports/BetaDeviceTest/20260627T052945Z`
- Proof log:
  `ios/Reports/BetaDeviceTest/20260627T052945Z/beta-device-test.jsonl`
- Automation log:
  `ios/Reports/Automation/20260627-143142-ipad-beta-device-test-latest.jsonl`
- Analyzer:
  `ios/Reports/Automation/20260627-143142-ipad-beta-device-test-nle-analysis.txt`

## Result

- Remote beta runner completed.
- App-container `Documents/test` contained:
  - `beta-device-test.jsonl`
  - `taption-heydealer-first180s.mp4`
- Proof log confirmed:
  - `media_file_exists=true`
  - `media_file_size_bytes=31094703`
  - `item_status=ready_to_play`
  - `item_duration_sec=180`
  - `player_rate=1` after playback start
  - completion at `current_frame=474`

## Analyzer Summary

- `playback_sample_count=8`
- `render_packet_sample_count=17`
- `display_fps_max=120`
- `observer_fps_max=30`
- `display_observer_decoupled=true`
- `codec_route_record_count=4`
- `frame_drop_count=0`
- `swiftui_publish_event_count=0`
- `playback_cache_rebuild_event_count=0`
- `cpu_p95_percent=66.8`

## Status

- The beta-only remote test execution path is proven on the connected iPad.
- The strict NLE runtime performance gate is still not closed because CPU p95 is
  `66.8`, above the current `65` target.
