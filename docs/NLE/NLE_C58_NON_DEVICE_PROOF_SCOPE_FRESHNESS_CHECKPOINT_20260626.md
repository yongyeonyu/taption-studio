# NLE C58 Non-Device Proof Scope Freshness Checkpoint

## Scope

- Stop treating every checkpoint-document commit as stale full non-device proof.
- Keep stale-proof rejection strict when app runtime, tests, project files, or
  non-device proof-runner scripts change.
- Keep stale-proof rejection strict when dirty or untracked app/test/proof-runner
  files exist.
- Preserve `git_sha_matches_head` as raw evidence while adding a narrower
  `proof_scope_matches_head` field for non-device proof compatibility.

## Changes

- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - The selected full non-device manifest now records:
    - `changes_since_manifest`
    - `dirty_changes`
    - `proof_relevant_changes_since_manifest`
    - `dirty_proof_relevant_changes`
    - `proof_scope_matches_head`
    - `proof_scope_status`
  - `proof_scope_matches_head` is true when the manifest SHA equals `HEAD`, or
    when changes since the manifest do not touch runtime/test/proof-runner paths.
    Dirty/untracked runtime/test/proof-runner paths still make it false.
  - Non-device-backed criteria report stale proof only when
    `proof_scope_matches_head == false`.
  - The proof-relevant path set includes app/runtime sources, unit/UI tests,
    tracked fixtures, Xcode project files, non-device proof runners, and their
    focused runner dependencies such as `Scripts/lib/xcode_logging.sh` and
    `Scripts/validate_version.sh`.
- Updated focused audit tests.
  - Docs-only commits after a manifest are treated as
    `compatible_non_runtime_changes`.
  - Runtime/proof-relevant commits after a manifest keep the proof stale.
  - Dirty docs remain compatible.
  - Dirty/untracked runtime or test files make the proof stale.
  - Runner dependency and fixture commits make the proof stale.
  - Unknown manifest SHAs remain `unknown` and stale.
- Classified Peirce's C58 read-only review as `수정채택`; the dirty-worktree and
  runner-dependency concerns were applied.

## Current Observation

- The selected full non-device manifest still records the C56 run SHA, so
  `git_sha_matches_head == false`.
- Since C56, the relevant changes are checkpoint docs and completion-audit
  metadata only.
- Completion audit now records:
  - `proof_scope_matches_head == true`
  - `proof_scope_status == compatible_non_runtime_changes`
  - `proof_relevant_changes_since_manifest == []`
  - `dirty_proof_relevant_changes == []`
- C57 real-device proof remains current but unavailable:
  - `status == unavailable`
  - `latest_log == null`

## Validation

- Python compile passed:
  - `ios/Reports/Logs/nle-c58-pycompile.log`
- Completion audit tests passed:
  - `ios/Reports/Logs/nle-c58-goal-completion-audit-tests-expanded.log`
- Completion audit remains `partial`:
  - `ios/Reports/Logs/nle-c58-goal-audit.json`
- `--require-complete` is expected to continue exiting `5` after final
  validation because real-device and software-codec release gates remain open.

## Proof Boundary

- This proves non-device proof freshness is now scope-aware.
- This does not prove connected-iPad 120Hz cadence.
- This does not prove connected-iPad CPU/frame-drop improvement.
- This does not prove blur/jitter or keyboard/focus behavior.
- This does not approve SwiftVLC/libVLC software-codec release readiness.
- The complete NLE goal remains `partial`.
