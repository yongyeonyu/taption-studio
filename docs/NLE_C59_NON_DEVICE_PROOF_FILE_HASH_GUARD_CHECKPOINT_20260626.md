# NLE C59 Non-Device Proof File Hash Guard Checkpoint

## Scope

- Strengthen full non-device rehearsal manifests so child proof files cannot be
  silently changed after a successful run.
- Keep existing path/existence checks, but add SHA-256 verification for the
  proof files that the top-level manifest references.
- Preserve backward compatibility for older manifests that do not yet have hash
  fields while making new C59+ manifests stronger.

## Changes

- Updated `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`.
  - The top-level full non-device manifest now records a `proof_files` object.
  - Each child proof file entry records:
    - `path`
    - `sha256`
    - `size_bytes`
  - Covered proof files are:
    - `preflight_log`
    - `generic_build_log`
    - `timeline_suite_manifest`
    - `av1_rehearsal_manifest`
- Updated `ios/Scripts/audit_nle_goal_completion.py`.
  - The audit recomputes SHA-256 for recorded proof files.
  - The selected manifest now reports:
    - `proof_file_hashes_match`
    - `proof_file_hash_mismatches`
    - `proof_file_metadata_missing`
    - `proof_file_path_mismatches`
    - per-proof-file `recorded_sha256`, current `sha256`, and
      `sha256_matches`
  - Non-device-backed criteria now report hash mismatches as stale/invalid
    proof.
  - For C59+ manifests, all expected `proof_files` entries must include
    `path`, `sha256`, and `size_bytes`.
  - Recorded proof-file paths must match the top-level manifest paths to avoid
    hashing one file while citing another.
  - Hash mismatch, missing hash metadata, size mismatch, or recorded/top-level
    path disagreement invalidates the selected full non-device manifest as
    non-device evidence.
- Updated focused audit tests.
  - A tampered child proof file is reported as a hash mismatch.
  - Legacy/unhashed manifests are reported as missing hash metadata.
  - Partial hash metadata is reported.
  - Recorded/top-level proof path disagreement is reported.
- Classified Helmholtz's C59 read-only review as `수정채택`; the optional-hash,
  mismatch-invalidity, and split-path findings were applied.

## Current Observation

- Before the C59 commit, completion audit correctly reports the dirty
  proof-runner change as proof-relevant:
  - `proof_scope_matches_head == false`
  - `proof_scope_status == dirty_relevant_changes`
  - `dirty_proof_relevant_changes` includes
    `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
- After the C59 commit, the full non-device rehearsal must be rerun so the
  current manifest contains the new hash fields.

## Validation

- Python compile passed:
  - `ios/Reports/Logs/nle-c59-pycompile.log`
- Completion audit tests passed:
  - `ios/Reports/Logs/nle-c59-goal-completion-audit-tests.log`
- Pre-commit completion audit remains `partial` and correctly marks the dirty
  proof-runner change as proof-relevant:
  - `ios/Reports/Logs/nle-c59-precommit-goal-audit.json`

## Proof Boundary

- This proves the non-device proof ledger can detect post-run child proof-file
  edits when the manifest records SHA-256 hashes.
- This does not prove connected-iPad 120Hz cadence.
- This does not prove connected-iPad CPU/frame-drop improvement.
- This does not prove blur/jitter or keyboard/focus behavior.
- This does not approve SwiftVLC/libVLC software-codec release readiness.
- The complete NLE goal remains `partial`.
