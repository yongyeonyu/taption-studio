# Handoff status

KPD handoff collaboration was reactivated by the representative on
`2026-07-16`. Dex remains the implementation, verification, integration,
release and reporting owner.

- Reuse the single 3-minute heartbeat attached to the current Codex task. Do
  not create a duplicate automation, KPD-side timer or filesystem watcher.
- KPD is a bounded read-only support delegate. It does not edit source, build,
  install, commit, push or make release decisions.
- `main` is the production baseline; only verified changes are merged/pushed.
- `DEX_handoff.md` records live Dex requests and `KPD_handoff.md` records KPD
  replies/status. Keep both compact.
- Remaining product work belongs in `docs/planning_queue/ACTION_ITEMS.md`.
- Device/log/screenshot evidence belongs under `ios/Reports/` or the relevant
  release/quality document, not in a growing handoff transcript.
- Completed handoff text is archived or reduced to a compact closeout. Git
  history remains the historical record.
- Every newly installed Taption app increments patch and build together; never
  treat a test runner reinstall as a new app release.
