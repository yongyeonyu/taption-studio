# NLE C62 Real-Device Visual Proof Gate Checkpoint - 2026-06-26

## Scope

- Add a structured real-device visual proof gate for the Complete NLE Transition.
- Keep the NLE goal open unless current connected-device screenshots prove the
  01.00.15 visual/interaction contract.
- Do not change runtime UI/UX, timeline rendering, playback sync, or codec
  behavior in this checkpoint.

## Contract

`docs/validation_evidence/nle_real_device_visual_proof.json` is the source of truth for
manual connected-device visual proof. The manifest must:

- use `schema_version: 1`;
- set `status: pass`;
- set `is_real_device_proof: true`;
- set `capture_source: connected_device`;
- match current `HEAD` in `git_sha`;
- include a non-empty `device_id`;
- reference a valid real-device log and real-device proof manifest;
- include `status: pass`, `screenshot_ref`, `analysis_ref`, `reviewer`, and
  `notes` for every required scenario.
- include local, non-simulator `screenshot_ref` and `analysis_ref` files with
  matching `screenshot_sha256` and `analysis_sha256` for every required
  scenario.
- have no dirty proof-relevant runtime/test/project/proof-runner files in the
  working tree when the proof is audited.

Required scenarios:

- `segment_fill_border`
- `playhead_tail`
- `resize_dashed_preview`
- `move_guide`
- `arrow_diamond_handles`
- `keyboard_focus_edit_mode`

Simulator screenshots, old-build screenshots, unchecked screenshots, and
reviewer-free screenshots are not accepted as NLE completion proof. URL refs
are also rejected; proof artifacts must be local files with hashes.

## Implementation

- Added `ios/Scripts/audit_nle_real_device_visual_proof.py`.
- Added `ios/Scripts/test_audit_nle_real_device_visual_proof.py`.
- Updated `ios/Scripts/audit_nle_goal_completion.py`:
  - added `real-device-visual-proof`;
  - wired the visual proof gate into `static-dynamic-layer-split`;
  - wired the visual proof gate into `v010015-ui-ux-unchanged`;
  - added the visual proof payload to the top-level completion audit output;
  - marked the new visual proof scripts as non-device proof-relevant files.
  - changed full non-device manifest selection from hardcoded filenames to
    newest `scope_kind=full_non_device_goal_rehearsal` manifest discovery, so
    custom checkpoint run IDs can become completion-audit evidence.
- Updated `ios/Scripts/run_nle_goal_protocol_preflight.sh` so the visual proof
  auditor tests run in the goal preflight.
- Classified Chandrasekhar's C62 review as `수정채택` and hardened the gate
  against simulator refs plus dirty proof-relevant files.

## Validation

- `python3 -m py_compile ios/Scripts/audit_nle_real_device_visual_proof.py ios/Scripts/test_audit_nle_real_device_visual_proof.py ios/Scripts/audit_nle_goal_completion.py ios/Scripts/test_audit_nle_goal_completion.py`
- `python3 ios/Scripts/test_audit_nle_real_device_visual_proof.py`
- `python3 ios/Scripts/test_audit_nle_goal_completion.py`
- `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root .`
- `ALLOW_MISSING_CAFFEINATE=1 RUN_GENERIC_BUILD=0 RUN_TIMELINE_REHEARSAL=0 RUN_AV1_REHEARSAL=0 TAPTION_NLE_GOAL_PREFLIGHT_RUN_ID=nle-c62-preflight-no-build ios/Scripts/run_nle_goal_protocol_preflight.sh`
- Post-commit full non-device rehearsal initially hit a transient AV1 XCTest
  failure; `TAPTION_AV1_REHEARSAL_RUN_ID=nle-c62-av1-retry ios/Scripts/run_av1_hevc_rehearsal.sh`
  passed, then `TAPTION_NLE_FULL_NON_DEVICE_RUN_ID=nle-c62-full-non-device-refresh-postcommit-retry ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
  passed and wrote a current custom manifest.
- After the C62 amend, `TAPTION_NLE_FULL_NON_DEVICE_RUN_ID=nle-c62-full-non-device-refresh-final ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
  passed and `audit_nle_goal_completion.py` selected
  `ios/Reports/Logs/nle-c62-full-non-device-refresh-final-manifest.json` with
  `proof_scope_status=current_sha` and matching proof hashes.

Current completion audit remains `partial`. That is expected: this checkpoint
adds the gate but does not supply the missing connected-iPad screenshots/logs.

## Proof Boundary

This checkpoint is proof-gate hardening only. It does not prove:

- blur-free segment fill/border on real iPad;
- stable playhead tail on real iPad;
- resize dashed preview parity;
- movement guide parity;
- arrow/diamond handle parity;
- keyboard/focus behavior on real iPad;
- 120Hz visual cadence;
- CPU/frame-drop improvement;
- AV1 real-device thermal/performance behavior;
- software-codec release readiness.
