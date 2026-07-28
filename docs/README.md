# Taption development documents

Sol uses a small core document set. Do not read the repository's historical Git
content unless current code and current evidence are insufficient.

## Default reading

1. [AGENTS.md](../AGENTS.md) — repository rules and product invariants.
2. [ACTION_ITEMS.md](planning_queue/ACTION_ITEMS.md) — unfinished work only.
3. [CODEMAP.md](project_reference/CODEMAP.md) — closest owner and focused tests.
4. [VALIDATION.md](quality_validation/VALIDATION.md) — minimum proof.
5. [COMPATIBLE_DEVICES.md](project_reference/COMPATIBLE_DEVICES.md) — device contract.
6. [VERSIONING.md](project_reference/VERSIONING.md) — version/install policy.
7. The release note in `release_notes/` matching `AppVersion.current`.

This index is the eighth core document.

## On-demand inputs

`product_behavior/`, `speech_stt/`, `design/` and the
[physical-device performance record](benchmarking.md) are opened only when the
current task directly touches those areas. They are not bootstrap material.

Generated build, test, device and runtime artifacts belong under
`ios/Reports/`; validation generators use `ios/Reports/ValidationEvidence/`.
Dated run evidence and generated snapshots do not belong in `docs/`.

## History

Handoffs, completed queues, agent packets and documentation snapshots are
intentionally absent. Past release notes remain under `release_notes/` as the
landing record. Use Git history only when a current issue requires historical
investigation.

There is no delegation or handoff automation in the repository.
