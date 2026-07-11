# Handoff status

KPD heartbeat/delegation is stopped. Dex is the sole implementation,
verification, integration and reporting owner until the representative gives a
new collaboration instruction.

- Do not create a heartbeat, watcher or replacement automation.
- `main` is the production baseline; only verified changes are merged/pushed.
- `KPD_handoff.md` and `DEX_handoff.md` contain only genuinely live cross-agent
  requests. With no active KPD lane they should remain empty.
- Remaining product work belongs in `docs/planning_queue/ACTION_ITEMS.md`.
- Device/log/screenshot evidence belongs under `ios/Reports/` or the relevant
  release/quality document, not in a growing handoff transcript.
- Completed handoff text is removed from the live files. Git history remains
  the historical record.
- Every newly installed Taption app increments patch and build together; never
  treat a test runner reinstall as a new app release.
