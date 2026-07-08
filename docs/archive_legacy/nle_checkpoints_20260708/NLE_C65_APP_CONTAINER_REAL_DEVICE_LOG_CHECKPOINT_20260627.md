# NLE C65 App-Container Real-Device Log Collection Checkpoint - 2026-06-27

## Scope

- Collect real iPad automation/interaction logs directly from the app data
  container after C64 proved install/launch.
- Run the strict final NLE analyzer against the collected logs.
- Make completion audit select the latest app-container real-device log manifest
  so analysis failures are not hidden behind older unavailable manifests.
- Do not change runtime UI/UX, playback behavior, timeline behavior, export, or
  codec behavior in this checkpoint.

## Result

Connected-device app-container log collection succeeded:

- collector script: `ios/Scripts/collect_device_automation_log.sh`
- device: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- app version/build: `01.00.15 (50)`
- latest log: `ios/Reports/Automation/20260627-002518-ipad-c65-latest.jsonl`
- input log: `ios/Reports/Automation/20260627-002518-ipad-c65-input.jsonl`
- collector stdout: `ios/Reports/Logs/nle-c65-collect-device-automation-log.out`
- collector stderr: `ios/Reports/Logs/nle-c65-collect-device-automation-log.err`

Strict final analyzer did not pass:

- manifest: `ios/Reports/Logs/nle-c65-app-container-real-device-log-manifest.json`
- analysis: `ios/Reports/Logs/nle-c65-app-container-real-device-log-analysis.txt`
- run log: `ios/Reports/Logs/nle-c65-app-container-real-device-log-run.log`
- status: `analysis_failed`
- analysis exit code: `5`

Important measured facts:

- `display_fps_max=120.0`
- `source_fps_max=30.0`
- `observer_fps_max=30.0`
- `display_observer_decoupled=true`
- `playback_sample_count=16`
- `cpu_p95_percent=99.1`
- `cache_rebuild_event_count=493`
- `playback_cache_rebuild_event_count=0`
- `swiftui_publish_event_count=0`
- `render_packet_sample_count=0`
- `codec_route_record_count=0`
- `frame_drop_evidence_record_count=0`

Analyzer failures:

- `session anchor missing automation_session_id`
- `render packet evidence missing samples=0 min=5`
- `cpu_p95 too high value=99.1 max=65.0`
- `missing frame-drop counter evidence`
- `missing full codec_route_* evidence`
- `cache_rebuild_events too high value=493 max=1`

This is the first C65 real-device runtime evidence from the app container. It
proves the current build can be launched and logged on the connected iPad, but
it also proves the NLE final runtime gates are not satisfied yet.

Locke reviewed this checkpoint as `수정채택`: adopt the app-container
real-device log selection, but report C65 as current negative runtime evidence,
not as unavailable/no-log evidence.

## Implementation

- Updated `ios/Scripts/audit_nle_goal_completion.py` so latest real-device
  manifest selection includes both:
  - `*real-device-proof*manifest.json`
  - `*real-device-log*manifest.json`
- Added a focused completion-audit test proving that
  `nle-c65-app-container-real-device-log-manifest.json` is selected when it is
  the newest real-device final-gate attempt.

## Validation

- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E ANALYZE_NLE_TIMELINE_LOG=1 Scripts/collect_device_automation_log.sh`
  - copied app-container `latest.jsonl`
  - copied app-container `input.jsonl`
  - analyzer exit code `5`
- `python3 ios/Scripts/run_nle_real_device_proof_gate.py --repo-root . --run-id nle-c65-app-container-real-device-log --final-gate --latest-log ios/Reports/Automation/20260627-002518-ipad-c65-latest.jsonl --input-log ios/Reports/Automation/20260627-002518-ipad-c65-input.jsonl`
  - wrote an `analysis_failed` manifest
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
  - 24 tests passed
- `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`
  - remains `partial`
  - selected C65 real-device manifest status `analysis_failed`
  - device launch precondition remains `proved`, `launch_status=launched`

## Proof Boundary

C65 is real-device evidence, but it is negative evidence. It must not be used to
close the final runtime criteria. It should be used to prioritize the next
implementation work:

1. Reduce real-device playback CPU p95 below the final gate (`<=65`).
2. Stop static/cache rebuild churn during playback (`493 -> <=1`, and ideally
   zero while playing).
3. Restore/emit render packet sample diagnostics required by the final gate.
4. Restore/emit frame-drop counter evidence.
5. Emit full codec route diagnostics in the real-device session.
6. Ensure session anchors include `automation_session_id`.
