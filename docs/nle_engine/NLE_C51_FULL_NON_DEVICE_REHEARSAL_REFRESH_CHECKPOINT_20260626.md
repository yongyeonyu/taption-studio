# NLE C51 Full Non-Device Rehearsal Refresh Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C51
phase: Completion Audit / Non-Device Rehearsal
lane: current full non-device manifest refresh
branch: main
baseline_tag: v01.00.15
current_start_commit: 9077a8de
device_id:
  - simulator iPad Air 11-inch (M4)
  - simulator iPad Air 13-inch (M4)
dirty_state_classification:
  - current-head non-device rehearsal proof refresh
  - support-agent output classification update
  - no runtime, UI, UX, codec, or timeline behavior change
rollback_point: 9077a8de
support_agent:
  - Anscombe: 수정채택; confirmed C51 should refresh the audit-selected
    non-device manifest and must not be reported as real-device proof.
```

## Problem

C50 left the full NLE goal `partial`. Several non-device-backed criteria no
longer needed new code, but they depended on the audit-selected full non-device
manifest being current. The selected manifest had to be rerun after the latest
checkpoint so stale C43/C48 proof would not shadow current `HEAD`.

## Change

- Reran `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh` at current
  `HEAD`.
  - run id: `nle-goal-full-non-device`
  - `is_real_device_proof`: `false`
  - includes goal preflight, generic iOS build, timeline rehearsal, timeline UI
    drift checks, and AV1 rehearsal.
- Classified the C51 subagent result in
  `docs/validation_evidence/nle_agent_output_classification.json`.
  - `Anscombe`: `수정채택`
  - adopted: rerun the audit-selected non-device manifest on current `HEAD`.
  - retained boundary: do not claim real-device behavior from simulator proof.

## Validation

- Full non-device rehearsal run:
  `ios/Reports/Logs/nle-c51-full-non-device-refresh-run.log`
- Audit-selected full non-device manifest:
  `ios/Reports/Logs/nle-goal-full-non-device-manifest.json`
  - `scope_kind == full_non_device_goal_rehearsal`
  - `is_real_device_proof == false`
  - `includes_goal_preflight == true`
  - `includes_generic_ios_build == true`
  - `includes_timeline_rehearsal == true`
  - `includes_timeline_ui_drift == true`
  - `includes_av1_rehearsal == true`
- Completion audit:
  `ios/Reports/Logs/nle-c51-full-non-device-refresh-audit.json`
  - overall status remains `partial`;
  - counts remain `proved=4`, `partial=6`, `unproved=4`;
  - selected non-device manifest is
    `nle-goal-full-non-device-manifest.json`;
  - selected non-device manifest `git_sha_matches_head == true`;
  - selected non-device manifest `missing_proof_files == []`;
  - stale C43/C48 manifest warnings are removed from
    `static-dynamic-layer-split`, `text-focus-stability`,
    `media-codec-route-owner-av1-hevc`, and `v010015-ui-ux-unchanged`.

## Proof Boundary

C51 proves only current non-device rehearsal freshness. It is simulator/build
proof, not connected-iPad behavior proof. It does not close iPad 120Hz cadence,
real-device display/observer decoupling, real-device CPU/frame-drop
improvement, blur/jitter proof, keyboard/focus proof, or software-codec release
readiness.
