# NLE C50 Real-Device Proof Refresh Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C50
phase: Completion Audit / Real-Device Proof Gate
lane: current real-device proof manifest selection
branch: main
baseline_tag: v01.00.15
current_start_commit: bde27b0a
device_id:
  - iPad Pro `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`: unavailable
  - iPhone 14 Pro `C44AF739-127D-572D-AD83-417C7E879045`: unavailable
dirty_state_classification:
  - completion-audit real-device manifest selector hardening
  - current-head unavailable-device proof refresh
  - no runtime, UI, UX, codec, or timeline behavior change
rollback_point: bde27b0a
support_agent: none
```

## Problem

C45 added the real-device proof gate runner, but the completion audit still
read a fixed C45 manifest. Later checkpoints can produce a newer real-device
manifest, and a future owner-uploaded iCloud log must be judged through the
latest selected manifest rather than a stale C45 path.

## Change

- Ran `ios/Scripts/run_nle_real_device_proof_gate.py` at current `HEAD`.
  - run id: `nle-c50-real-device-proof-refresh`
  - status: `unavailable`
  - `is_real_device_proof`: `false`
  - no iCloud `TaptionLogs-*.txt` was found.
- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - `latest_real_device_manifest()` now selects the newest
    `*real-device-proof*manifest.json` candidate.
  - The selected manifest records `candidate_paths`, `current_git_sha`, and
    `git_sha_matches_head`.
  - real-device missing reasons now refer to the selected proof gate instead of
    hardcoded C45 text.
- Updated `ios/Scripts/test_audit_nle_goal_completion.py`.
  - Fixture proves a fresh C50-style real-device manifest is selected over a
    stale C45 manifest.

## Validation

- Real-device proof refresh run:
  `ios/Reports/Logs/nle-c50-real-device-proof-refresh-run.log`
- Real-device proof manifest:
  `ios/Reports/Logs/nle-c50-real-device-proof-refresh-manifest.json`
- Python compile:
  `ios/Reports/Logs/nle-c50-real-device-manifest-selector-pycompile.log`
- Completion-audit tests:
  `ios/Reports/Logs/nle-c50-real-device-manifest-selector-tests.log`
- Live completion audit:
  `ios/Reports/Logs/nle-c50-real-device-proof-refresh-audit.json`
  - overall status remains `partial`;
  - counts remain `proved=4`, `partial=6`, `unproved=4`;
  - selected real-device manifest is
    `nle-c50-real-device-proof-refresh-manifest.json`;
  - selected manifest `status == unavailable`;
  - selected manifest `git_sha_matches_head == true`.
- Current snapshot audit:
  `ios/Reports/Logs/nle-c50-current-snapshot-audit.json`
  - status: `pass`
- C50 goal preflight:
  `ios/Reports/Logs/nle-c50-real-device-proof-refresh-preflight.log`
  - status: `pass`

## Proof Boundary

C50 proves only that the current real-device proof gate is selected and fresh.
It is not behavior proof. The real-device completion gates remain open until a
current connected-iPad or iCloud log passes the strict analyzer.
