# NLE C45 Real-Device Proof Gate Runner Checkpoint

Date: 2026-06-26

## Purpose

Add a repeatable real-device proof gate for the Complete NLE Transition target.

Current devices are visible but unavailable, and no current iCloud Taption log
exists. C45 therefore does not prove real-device behavior; it creates the gate
that will turn the next current iPad/iCloud log into strict analyzer proof.

## Changes

- Added `ios/Scripts/run_nle_real_device_proof_gate.py`.
  - Records connected-device listing output.
  - Finds the latest iCloud `TaptionLogs-*.txt` when no explicit log is passed.
  - Runs `analyze_device_timeline_log.py` when a log exists.
  - Supports `--final-gate` for strict NLE completion analyzer arguments.
  - Supports `--require-proof` so missing proof exits `5`.
  - Writes a manifest with `status`, `is_real_device_proof`, log paths, analyzer
    exit code, and proof boundary.
- Added `ios/Scripts/test_run_nle_real_device_proof_gate.py`.
  - No-log fixture writes `status=unavailable`.
  - `--require-proof` fails without a log.
  - Analyzer success fixture writes `status=proved`.
  - Analyzer failure fixture writes `status=analysis_failed`.
- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - Reads the C45 real-device proof manifest.
  - Carries `status=unavailable` into real-device completion criteria.
- Updated `ios/Scripts/run_nle_goal_protocol_preflight.sh`.
  - Runs C45 runner tests.

## Current Result

- Connected physical iPad/iPhone:
  - reported by `ios/Scripts/list_test_devices.sh`;
  - both currently `unavailable`.
- Latest iCloud Taption log:
  - not found.
- C45 real-device proof manifest:
  - `ios/Reports/Logs/nle-c45-real-device-proof-gate-manifest.json`
  - `status=unavailable`
  - `is_real_device_proof=false`
- Expected negative gate:
  - `--require-proof` exits `5`.

## Validation

- Python compile:
  `python3 -m py_compile ios/Scripts/run_nle_real_device_proof_gate.py ios/Scripts/test_run_nle_real_device_proof_gate.py`
  - log: `ios/Reports/Logs/nle-c45-real-device-proof-gate-pycompile.log`
- Focused tests:
  `python3 ios/Scripts/test_run_nle_real_device_proof_gate.py`
  - log: `ios/Reports/Logs/nle-c45-real-device-proof-gate-tests.log`
  - result: 4 tests passed.
- Current environment probe:
  `python3 ios/Scripts/run_nle_real_device_proof_gate.py --repo-root . --run-id nle-c45-real-device-proof-gate`
  - log: `ios/Reports/Logs/nle-c45-real-device-proof-gate-run.log`
  - manifest: `ios/Reports/Logs/nle-c45-real-device-proof-gate-manifest.json`
  - result: `status=unavailable`, `is_real_device_proof=false`.
- Negative proof gate:
  `python3 ios/Scripts/run_nle_real_device_proof_gate.py --repo-root . --run-id nle-c45-real-device-proof-gate-require --require-proof`
  - log: `ios/Reports/Logs/nle-c45-real-device-proof-gate-require.log`
  exits `5`, expected.
- Completion audit:
  - log: `ios/Reports/Logs/nle-c45-goal-completion-audit.json`
  - result: `status=partial`; C45 real-device manifest is recorded as
    `status=unavailable`.
- Current snapshot audit:
  - log: `ios/Reports/Logs/nle-c45-current-snapshot-audit.json`
  - result: passed.
- Goal preflight:
  - log:
    `ios/Reports/Logs/nle-c45-real-device-proof-gate-preflight-generic-ios-build.log`
  - result: passed.

## Proof Boundary

C45 is not real-device behavior proof. `status=unavailable` means no current
connected-iPad/iCloud playback log was available to analyze. Simulator and
non-device proof still cannot close iPad 120Hz, CPU/frame-drop, blur/jitter,
keyboard/focus, or representative AV1 runtime gates.

## Verdict

The real-device completion gates remain open, but the next available device log
now has a single strict proof runner.
