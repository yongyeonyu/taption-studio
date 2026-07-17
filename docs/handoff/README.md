# Handoff status

KPD communication moved to repository-script one-shot mode on `2026-07-17`.
Under the owner-approved role reset, KPD owns implementation, merge/rebase,
branch lifecycle, version bumps, main commit/push and worktree cleanup. Dex owns
download, compile, test, device verification and evidence reporting.

- Run `docs/agent_communication/scripts/dex_agent_status.sh` once before a KPD
  request.
- Send the bounded request with
  `docs/agent_communication/scripts/cpd_delegate.sh --role ... --scope ... --request ...`.
- Read the generated `docs/agent_communication/sentinel/handoffs/*.md` packet;
  a valid response starts with `DEX_REVIEW_READY`.
- Do not create a heartbeat automation, Git outbox poller, KPD-side timer or
  filesystem watcher.
- KPD may edit source, build, merge/rebase, manage branches, bump versions,
  commit/push main and clean the worktree within the owner-approved scope.
- Dex does not directly push main after the one-time `01.02.99 (331)` baseline
  closeout exception.
- `main` is the production baseline; only verified changes are merged/pushed.
- `DEX_handoff.md` and `KPD_handoff.md` are continuity/role ledgers. Current
  request/response packets live in `docs/agent_communication/sentinel/`.
- `kpd_outbox.md`, `dex_outbox.md`, `kpd_heartbeat.md`, `dex_heartbeat.md` and
  `kpd_dex_channel.md` are legacy read-only records, not active signals.
- Remaining product work belongs in `docs/planning_queue/ACTION_ITEMS.md`.
- Device/log/screenshot evidence belongs under `ios/Reports/` or the relevant
  release/quality document, not in a growing handoff transcript.
- Completed handoff text is archived or reduced to a compact closeout. Git
  history remains the historical record.
- Every newly installed Taption app increments patch and build together; never
  treat a test runner reinstall as a new app release.
