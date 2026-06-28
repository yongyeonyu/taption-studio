# NLE C10 Device Timeline Analyzer Guard Checkpoint

## NLE_EXECUTION_CHECKPOINT

- id: `C10`
- phase: completion proof guard restoration
- lane: real-device log analyzer gate
- branch: `main`
- base_commit: `e774b1eb`
- changed_files:
  - `ios/Scripts/analyze_device_timeline_log.py`
  - `ios/Scripts/test_analyze_device_timeline_log.py`
  - `ios/Scripts/collect_device_automation_log.sh`
  - `docs/nle_engine/NLE_C10_DEVICE_TIMELINE_ANALYZER_GUARD_CHECKPOINT_20260626.md`
  - `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`
  - `docs/nle_engine/NLE_GOAL_PROTOCOL.md`
  - `docs/planning_queue/ACTION_ITEMS.md`
  - `docs/quality_validation/test_result.md`
- jammini_handoffs: none
- codex_subagents: none
- validation:
  - script syntax:
    `bash -n ios/Scripts/collect_device_automation_log.sh ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`
  - Python compile:
    `python3 -m py_compile ios/Scripts/analyze_device_timeline_log.py ios/Scripts/test_analyze_device_timeline_log.py`
  - focused analyzer tests:
    `ios/Reports/Logs/nle-c10-device-timeline-analyzer-tests.log`
- simulation: local fixture-based script tests only
- device_logs: none
- known_risks:
  - This restores the proof guard; it does not create new real-device proof.
  - The analyzer can reject stale/launch-only/under-sampled logs once a current
    iPad log exists, but the physical device is still required for final NLE
    performance, visual, keyboard/focus, and AV1 device claims.
- commit: this C10 checkpoint commit
- push: `origin/main` after this C10 checkpoint commit
- next_checkpoint: collect a current real-iPad log and run this analyzer with
  final-run thresholds.

## Restored Guard

`docs/nle_engine/NLE_GOAL_PROTOCOL.md` requires device timeline log analyzers with minimum
playback-sample checks before completion can be claimed. This checkpoint restores
that guard as a current script instead of relying on historical test-result
mentions.

The analyzer reports and optionally gates:

- fresh `app_launched` / `diagnostic_session_started` anchor with session id;
- input-log session mismatch;
- minimum playback sample count;
- backend drift;
- display cadence evidence from `display_hz` / `display_fps`;
- observer FPS bounded by source FPS;
- playback CPU p95;
- frame-drop count and frame-drop p95;
- `codec_route_*` route evidence;
- keyboard-hide and focus-acquire churn counts;
- cache rebuild and SwiftUI publish event counts.

`collect_device_automation_log.sh` can run the analyzer immediately after a
device log copy:

```bash
(cd ios && \
  ANALYZE_NLE_TIMELINE_LOG=1 \
  NLE_ANALYZER_ARGS="--require-fresh --min-playback-samples 1 --min-display-fps 120 --require-observer-source-bound" \
  DEVICE_ID=<device-id> \
  Scripts/collect_device_automation_log.sh)
```

The analyzer output is written next to the copied logs as
`*-nle-analysis.txt`.
