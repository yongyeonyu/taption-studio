# NLE C48 Full Non-Device Rehearsal Refresh Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C48
phase: Completion Audit / Non-Device Proof Refresh
lane: current-head full non-device rehearsal manifest
branch: main
baseline_tag: v01.00.15
current_start_commit: 5f8ac313
device_id: not used for this non-device rehearsal checkpoint
dirty_state_classification:
  - completion-audit manifest selector hardening
  - current-head full non-device rehearsal proof refresh
  - no runtime, UI, UX, codec, or timeline behavior change
rollback_point: 5f8ac313
support_agent: none
```

## Problem

C43 added a full non-device rehearsal manifest, but later checkpoints made that
manifest stale relative to `HEAD`. C47 showed that the completion audit still
read the old C43 manifest path, so several partial criteria carried a stale
`git_sha` warning even after a fresh full non-device rehearsal was run.

## Change

- Ran the full non-device rehearsal at current `HEAD`.
  - output manifest:
    `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
  - manifest `git_sha` matches current `HEAD`.
  - timeline 11-inch/13-inch owner suite passed.
  - timeline 11-inch/13-inch UI drift smoke passed.
  - generic iOS build passed.
  - AV1 -> HEVC rehearsal passed.
- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - `latest_manifest()` now selects the newest full non-device manifest
    candidate from:
    - `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
    - `ios/Reports/Logs/nle-c43-full-non-device-goal-manifest.json`
  - the selected manifest still has proof-file existence and `HEAD` matching
    checks.
- Updated `ios/Scripts/test_audit_nle_goal_completion.py`.
  - fixture proves fresh full non-device manifest selection over stale C43
    manifest.

## Validation

- Full non-device rehearsal:
  `ios/Reports/Logs/nle-c48-full-non-device-rehearsal.log`
- Rehearsal manifest:
  `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
- Python compile:
  `ios/Reports/Logs/nle-c48-full-non-device-manifest-pycompile.log`
- Completion-audit tests:
  `ios/Reports/Logs/nle-c48-full-non-device-manifest-audit-tests.log`
- Live completion audit:
  `ios/Reports/Logs/nle-c48-full-non-device-refresh-audit.json`
  - overall status remains `partial`;
  - selected manifest is `nle-goal-full-non-device-manifest.json`;
  - selected manifest `git_sha_matches_head == true`;
  - stale manifest warnings are removed from non-device dependent criteria.
- Current snapshot audit:
  `ios/Reports/Logs/nle-c48-current-snapshot-audit.json`
  - result: `pass`, latest checkpoint `48`.
- Goal preflight:
  `ios/Reports/Logs/nle-c48-full-non-device-refresh-preflight.log`
  - result: passed.

## Proof Boundary

C48 refreshes current non-device proof only. It does not prove connected-iPad
120Hz cadence, CPU/frame-drop improvement, blur/jitter behavior, keyboard/focus
stability, AV1 real-device thermal/performance, or software-codec release
readiness.
