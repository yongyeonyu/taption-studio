# NLE C46 Active Subtitle Lookup Proof Checkpoint - 2026-06-26

## NLE_EXECUTION_CHECKPOINT

```text
id: C46
phase: Completion Audit / Playback Hot Path Proof
lane: active subtitle indexed lookup evidence
branch: main
baseline_tag: v01.00.15
current_start_commit: 62f236d9
device_id: not used for this non-device audit checkpoint
dirty_state_classification:
  - completion-audit evidence refinement
  - no UI / UX behavior changes
rollback_point: 62f236d9
support_agent:
  - Aquinas explorer: read-only owner-path check for playback active subtitle lookup
```

## Problem

C3b already introduced `FrameClockSegmentIndex` and wired playback active
subtitle sync through the cached timeline indexes, but C44 completion audit only
classified `active-subtitle-indexed-lookup` from prose markers. That left the
gate as `partial` even though the owner path and focused tests existed.

## Change

- Updated `ios/Scripts/audit_nle_goal_completion.py` to inspect structured
  active-subtitle lookup evidence:
  - `FrameClockSegmentIndex` owner and binary-search/pruning markers;
  - `PlaybackSubtitleSync` index overloads;
  - `ContentViewModel.TimelineCache` stored frame indexes;
  - `ContentViewModel+Playback.syncPlaybackActiveSubtitleIfNeeded` hot-path
    usage of `timelineSubtitleFrameIndex`;
  - `PlaybackSubtitleSyncTests` focused index tests.
- Updated `ios/Scripts/test_audit_nle_goal_completion.py` so fixture repos prove
  the happy path and fail back to `partial` when focused index tests are absent.

## Validation

- Python compile:
  `ios/Reports/Logs/nle-c46-active-subtitle-lookup-pycompile.log`
- Completion-audit tests:
  `ios/Reports/Logs/nle-c46-active-subtitle-lookup-audit-tests.log`
- Live completion audit:
  `ios/Reports/Logs/nle-c46-active-subtitle-lookup-audit.json`
  - overall status remains `partial`;
  - `active_subtitle_lookup.status == proved`;
  - counts moved to `proved=2`, `partial=8`, `unproved=4`.
- Focused Swift playback subtitle sync tests:
  `ios/Reports/Logs/nle-c46-playback-subtitle-sync-tests.log`
- Focused ViewModel integration test:
  `ios/Reports/Logs/nle-c46-content-view-model-active-subtitle-tests.log`
- C46 goal preflight:
  `ios/Reports/Logs/nle-c46-active-subtitle-lookup-preflight.log`

## Proof Boundary

This checkpoint proves the active subtitle lookup completion gate is backed by
current code and focused tests. It does not prove connected-iPad performance,
120Hz cadence, blur/jitter behavior, software-codec release readiness, or final
NLE completion. Those gates remain open.
