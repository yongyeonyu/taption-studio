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
- latest NLE snapshot token: C104 retained render packet diagnostics is the
  latest code/proof checkpoint.
- current NLE conclusion:
  - C101 AV-only proof passed with CPU p95 `5.3` / `5.9`, display `120.0`,
    observer/source `30.0`, frame drops `0`, failures `[]`.
  - C102 coalescing proof partially improved snap-off CPU p95 to `94.0`, but
    snap-on remained high at `96.6`.
  - C103 connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c103-changed-feature-20260628T2234Z/`.
  - C103 dense snap-on/off proof passed with display `120.0`, source/observer
    `30.0`, frame drops `0`, playback cache rebuilds `0`, render packet samples
    `17`, SwiftUI publish events `0`, C103 fields present, and visual snapshots
    captured.
  - C103 did not reduce the current dense CPU owner enough: CPU p95 stayed near
    `97.0`, and `subtitle_render_node_skipped_count=0`. Next NLE owner is
    retained render packets, off-main text measurement, overlay layer ownership,
    or diagnostics I/O, not AV playback.
  - C104 connected-iPad changed-feature proof passed `basic_features` and
    `nle_playback`:
    `ios/Reports/BetaDeviceTest/c104-changed-feature-20260628T2303Z/`.
  - C104 device analyzer recorded C104 fields in all `16` render packet samples,
    retained-window cache hits `15`, retained-window misses `0`,
    playback stability key changes `0`, playback cache rebuilds `0`, frame drops
    `0`, and CPU p95 `95.6`. The next NLE owner is off-main text measurement,
    overlay layer invalidation, or diagnostics I/O rather than retained
    render-window churn.
- current Recognition/STT conclusion:
  - latest medium force-delete and immediate progress proof:
    `ios/Reports/BetaDeviceTest/20260628T1142Z-stt-medium-force-delete-progress-scriptfix/`
  - Start progress was visible via `progress.stt_recognition`,
    `tap_to_progress_elapsed_sec=0.0280945`, `progress_fraction=0.12`.
  - progressive Korean warm proof remains
    `ios/Reports/WhisperProgressiveProof/stt-first-visible-warm-ko-20260628T064313Z/`.
- latest docs/action queue validation:
  - `git diff --check`
  - `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_validation_matrix.py`
  - focused `TimelineRenderSurfaceStaticCacheTests`
  - generic iOS build
  - connected-iPad changed-feature proof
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
