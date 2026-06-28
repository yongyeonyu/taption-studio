# test_result.md

This file keeps only the current verification snapshot. Full historical content
was archived to `docs/archive_legacy/live_doc_full_snapshots_20260628/test_result_full.md`.

## Current Verification Snapshot

- date: `2026-06-28`
- branch: `main`
- app version/build: `01.00.19 (75)`
- TestFlight: build `75` is `VALID` / `INTERNAL_ONLY`, delivery UUID
  `7919fed2-fa94-433b-8ee8-44d4b6384376`.
- current execution source: `docs/planning_queue/ACTION_ITEMS.md`
- latest release note: `docs/release_notes/RELEASE_v01.00.19.md`
- latest NLE snapshot token: `NLE C97` playback projection reuse remains the
  latest top-level checkpoint doc. C101/C102 are current proof runs recorded in
  `docs/nle_engine/optimize.md` and `ACTION_ITEMS.md`, but the top-level
  checkpoint filename head is still C97.
- current NLE conclusion:
  - C101 AV-only proof passed with CPU p95 `5.3` / `5.9`, display `120.0`,
    observer/source `30.0`, frame drops `0`, failures `[]`.
  - C102 coalescing proof partially improved snap-off CPU p95 to `94.0`, but
    snap-on remained high at `96.6`.
  - next NLE owner is visible-range/render-node fan-out, not AV playback.
- current Recognition/STT conclusion:
  - latest medium force-delete and immediate progress proof:
    `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
  - Start progress was visible via `progress.stt_recognition`,
    `tap_to_progress_elapsed_sec=0.0280945`, `progress_fraction=0.12`.
  - progressive Korean warm proof remains
    `ios/Reports/WhisperProgressiveProof/stt-first-visible-warm-ko-20260628T064313Z/`.
- latest docs/action queue validation:
  - `git diff --check`
  - `ios/Scripts/check_agent_harness.sh`
  - `python3 ios/Scripts/test_audit_nle_goal_completion.py`
  - `python3 ios/Scripts/test_audit_nle_validation_matrix.py`
  - focused `PlayheadVisualStateTests`
  - generic iOS build
- release-vs-behavior note: archive/export/upload and TestFlight VALID are
  delivery proof, not current connected-iPad behavior proof.

## Active Proof Rules

- Record new live verification here only as a short current snapshot.
- Move detailed old logs, long command output, and completed proof narratives to:
  - `ios/Reports/`
  - `docs/planning_queue/complete_action_item.md`
  - `docs/archive_legacy/`
  - git history
- Do not paste full Xcode logs into this file.
