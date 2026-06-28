# NLE C78 Diagnostics Final-Gate Log Checkpoint - 2026-06-27

## Scope

- Make beta real-device final-gate reports carry the same session identity as
  app automation logs.
- Copy app automation `latest.jsonl` and `input.jsonl` into each beta device
  report when present.
- Allow `run_beta_device_test.sh` to run the NLE timeline analyzer directly
  against the copied automation logs.

## Implementation

- `BetaDeviceTestFileEventLogger` now injects
  `AutomationLogger.automationSessionID` into every beta proof-log record.
- `run_beta_device_test.sh` now copies:
  - `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/latest.jsonl`
  - `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/input.jsonl`
- `run_beta_device_test.sh` now honors `ANALYZE_NLE_TIMELINE_LOG=1` and writes
  `nle-device-timeline-analysis.txt` inside the same report directory.

## Evidence

- Connected-iPad run:
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/beta-device-test-diagnostics-final-gate.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/automation-latest.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/automation-input.jsonl`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/nle-device-timeline-analysis.txt`
  - `ios/Reports/BetaDeviceTest/20260627T092000Z-diagnostics-final-gate/device-terminate-status.txt`

## Result

- `automation_session_id`: `D582B9D8-2CD3-4810-9A83-6F5F50B0EC15`.
- Beta proof log records include the same `automation_session_id`.
- NLE analyzer result: `failures=[]`.
- App version/build: `01.00.18 (74)`.
- Display/source/observer cadence:
  - display max `120.0`
  - source max `30.0`
  - observer max `30.0`
  - display/observer decoupled `true`
- Playback evidence:
  - playback samples `4`
  - render packet samples `9`
  - CPU p95 `43.0`
  - frame drop count `0`
  - frame-drop evidence records `5`
- Route/cache/publish evidence:
  - codec route records `4`
  - cache rebuild events `1`
  - playback cache rebuild events `0`
  - SwiftUI publish event count `0`
- Input log session counts:
  - `D582B9D8-2CD3-4810-9A83-6F5F50B0EC15: 8`
- Post-test app termination: `status=terminated`.

## Validation

- `bash -n ios/Scripts/run_beta_device_test.sh`
- `git diff --check`
- `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DebugVerifyDerivedData-C78 build -quiet`
- `DEVICE_ID=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E TEST_PLAN=nle_playback RUN_ID=20260627T092000Z-diagnostics-final-gate PROOF_LOG_FILENAME=beta-device-test-diagnostics-final-gate.jsonl PLAYBACK_SECONDS=8 PROOF_TIMEOUT_SECONDS=180 ANALYZE_NLE_TIMELINE_LOG=1 NLE_ANALYZER_ARGS="--require-fresh --expected-version 01.00.18 --expected-build 74 --min-playback-samples 1 --min-render-packet-samples 1 --min-display-fps 119 --require-observer-source-bound --require-display-observer-decoupled --require-codec-route --require-frame-drop-evidence --max-frame-drop-count 0 --require-cache-rebuild-counter-evidence --max-cache-rebuild-events 1 --max-playback-cache-rebuild-events 0 --require-swiftui-publish-counter-evidence --max-swiftui-publish-events 0" ios/Scripts/run_beta_device_test.sh`

## Jammini Disposition

- Handoff:
  `docs/agent_communication/sentinel/handoffs/review_nle_diagnostics_final_gate_log_20260627.md`
- Dex disposition: 수정채택.
- Adopted:
  - proof log session id injection;
  - same-report automation log collection;
  - final-gate analyzer execution from `run_beta_device_test.sh`.
- Deferred:
  - multi-file log mixer inside `analyze_device_timeline_log.py`; current
    analyzer source remains copied `automation-latest.jsonl` with optional input
    session cross-check.
