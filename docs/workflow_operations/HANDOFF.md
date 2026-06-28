# Handoff

This compact handoff contract defines what a future Codex session should leave
behind before closing a meaningful task. The full pre-compaction handoff history
lives in `docs/archive_legacy/live_doc_full_snapshots_20260628/HANDOFF_full.md`.

## Current Baseline

- repo root: `/Users/u_mo_c/Documents/taption`
- active iOS workspace: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- canonical branch: `main`
- current release checkpoint: `01.00.19 (75)`
- latest release tag: `v01.00.19`
- active execution queue: `docs/planning_queue/ACTION_ITEMS.md`
- agent workflow router: `docs/workflow_operations/AGENT_HARNESS.md`
- latest verification snapshot: `docs/quality_validation/test_result.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`

Always verify live repo state with `git status --short --branch`. Treat
TestFlight/build/install proof and actual UX behavior proof as separate
evidence surfaces.

## Latest Repository Note

2026-06-28:

- `01.00.19 (75)` TestFlight closeout is valid/internal-only.
- Device runtime behavior remains separate from release upload proof.
- Current execution source of truth is `docs/planning_queue/ACTION_ITEMS.md`.
- Historical release, NLE, STT, Jammini, and long handoff notes were compacted
  into `docs/archive_legacy/`.

## Required Closeout

Every meaningful handoff must state:

1. what changed
2. owner files touched
3. validation commands and results
4. reports, logs, snapshots, or evidence paths updated
5. skipped validation or blockers
6. next action item
7. unrelated dirty files that were already present

## Task Routes

- Docs-only task: update `docs/README.md` or the relevant folder README, run
  `git diff --check`, and confirm active/archive routing is still clear.
- Product or UX task: update owning product docs/help/tests when behavior
  changes, then run the narrowest unit/build/log proof that covers the owner
  path. Visual or interaction-heavy work needs screenshot, simulator, or
  connected-device evidence when in scope.
- Release task: update version sources, release note, validation snapshot, and
  run `cd ios && Scripts/validate_version.sh`. Keep archive/export/upload proof
  separate from connected-device behavior proof.
- Agent/Jammini task: use
  `docs/agent_communication/sentinel/handoffs/*.md` for physical packets and
  keep `docs/agent_communication/sentinel/handoff.md` compact.

## Preferred Locations

- active queue: `docs/planning_queue/ACTION_ITEMS.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`
- validation policy: `docs/quality_validation/VALIDATION.md`
- generated evidence: `ios/Reports/`
- release note: `docs/release_notes/RELEASE_v01.00.19.md`
- historical archive: `docs/archive_legacy/`

Do not copy long dated logs back into this file. Summarize the current truth and
point to the artifact path.
