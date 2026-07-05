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
- current TestFlight checkpoint: `01.00.56 (113)` / `VALID` / `INTERNAL_ONLY`
- latest release tag: `v01.00.19`
- active execution queue: `docs/planning_queue/ACTION_ITEMS.md`
- agent workflow router: `docs/workflow_operations/AGENT_HARNESS.md`
- latest verification snapshot: `docs/quality_validation/test_result.md`
- completed queue history: `docs/planning_queue/complete_action_item.md`

Always verify live repo state with `git status --short --branch`. Treat
TestFlight/build/install proof and actual UX behavior proof as separate
evidence surfaces.

## Latest Repository Note

2026-07-06:

- `01.00.56 (113)` TestFlight delivery is valid/internal-only; latest public
  release tag remains `v01.00.19`.
- Commit `dfc006497` is pushed to `origin/main` after the edit-mode keyboard
  focus reacquisition/source fix, scrub seek throttle, and photo-library project
  runtime restore tests.
- Connected iPad install/launch proof exists in `ios/Reports/Logs/device-build.log`,
  `ios/Reports/Logs/device-install.log`, and `ios/Reports/Logs/device-launch.log`;
  it is not owner-workflow keyboard-stuck closure proof.
- The latest touch manual gate attempt is
  `ios/Reports/Automation/20260706-024714-ipad-physical-two-finger-slice-manual-*`;
  the touch surface was enabled, but no physical two-finger UITouch slice reached
  the app, so the live item remains open.
- The latest touch manual gate harness hardening is
  `ios/Reports/Automation/20260706-031946-ipad-physical-two-finger-readiness-strict-smoke-*`;
  the gate now waits for strict current-launch fixture readiness, records the
  manual proof window, uses stable second-pass copies before analysis, and the
  analyzer rejects zero-offset visual reset logs as physical slice visual proof.
  The smoke proved current-session readiness/stable copy, then correctly failed
  with `surface_enabled_no_uitouch` because no real two-finger drag was
  performed.
- `docs/validation_evidence/live_action_item_gates_20260705.json` and
  `docs/validation_evidence/live_action_item_runbook_20260705.md` now account
  for all `10` live queue items, including
  `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`.
- The latest waveform loading fix is source/test/build/iPad-log proved: prepatch
  device session `203F3CCA-99E2-4267-A039-A0CC5A5CC5AD` emitted
  `waveform_partial_loaded` `1787` times and final loaded at `394507ms`; the
  patched progress-publish policy reduced postpatch iPad fixture runs to `3-4`
  partial publishes with final loaded at `2485ms` / `4223ms`. See
  `ios/Reports/Automation/20260706-025612-ipad-waveform-fresh-latest.jsonl`,
  `ios/Reports/BetaDeviceTest/waveform-progress-postpatch-20260706T0304Z/`,
  and
  `ios/Reports/Automation/20260706-030534-ipad-waveform-postpatch-alive-latest.jsonl`.
- The latest touch/NLE response optimization skips redundant multi-source NLE
  AV composition/player rebuilds when the current player/export runtime and
  waveform cache key already match the requested clip/FPS signature, and skips
  duplicate trackpad slice visual no-op state/log writes. Focused NLE tests,
  focused trackpad/source tests, `git diff --check`, and generic iOS build
  passed. This is not closure proof for the physical two-finger UITouch gate.
- The latest standalone VAD optimization keeps manual VAD behavior intact while
  throttling speech-region progress through `WaveformProgressPublishPolicy` and
  moving standalone/background speech-region extraction priority to `.utility`.
  Focused Core tests, focused VAD/ViewModel regression tests, `git diff --check`,
  and generic iOS build passed; connected-iPad VAD popup/overlay visual proof
  remains open.
- The latest C132 speed slice adds retained visible-window subtitle layout
  caching in `SubtitleFrameTrackView` and emits
  `c132_retained_visible_window_layout_cache_*` render-packet diagnostics.
  Focused render-window/static-cache/source tests, `git diff --check`,
  `validate_version.sh`, and generic iOS build passed; connected-iPad C132
  runtime-log proof and physical UITouch proof remain open.
- Device runtime behavior remains separate from release upload/install proof.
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
- release note: `docs/release_notes/RELEASE_v01.00.56.md`
- historical archive: `docs/archive_legacy/`

Do not copy long dated logs back into this file. Summarize the current truth and
point to the artifact path.
