# Taption development documents

A small core set. Do not read historical Git content unless current code and
current evidence are insufficient.

## Default reading

1. [AGENTS.md](../AGENTS.md) — repository rules and product invariants.
2. [ACTION_ITEMS.md](planning_queue/ACTION_ITEMS.md) — unfinished work only.
3. [CODEMAP.md](project_reference/CODEMAP.md) — closest owner and focused tests.
4. [VALIDATION.md](quality_validation/VALIDATION.md) — minimum proof.
5. [COMPATIBLE_DEVICES.md](project_reference/COMPATIBLE_DEVICES.md) — device contract.
6. [VERSIONING.md](project_reference/VERSIONING.md) — version/install policy.
7. The release note in `release_notes/` matching `AppVersion.current`.

This index is the eighth core document.

## Owner track and device handoff

These live at the repository root because two roles read them, not one:

- [KPD_OWNER_DIRECTIVES.md](../KPD_OWNER_DIRECTIVES.md) — the owner's standing
  contracts and every open decision. Contracts 1–16 there are the verdict basis
  for timeline work; nothing in `docs/` overrides them.
- [DEX_HANDOFF_PROMPT.md](../DEX_HANDOFF_PROMPT.md) — the physical-device
  verification loop: what to install, what counts as evidence, what to collect.

`handoff/` is the exchange folder for that loop (gitignored). `pending-tests.md`
carries what each commit still needs from a device; `screenshot-requests.md`
carries what needs to be seen rather than measured. A device cycle writes a
dated folder there ending in `summary.md`.

## On-demand inputs

`product_behavior/`, `speech_stt/`, `design/` and the
[physical-device performance record](benchmarking.md) are opened only when the
current task directly touches those areas. They are not bootstrap material.

Generated build, test, device and runtime artifacts belong under
`ios/Reports/`; validation generators use `ios/Reports/ValidationEvidence/`.
Dated run evidence and generated snapshots do not belong in `docs/`.

## History

Completed queues and documentation snapshots are intentionally absent. Past
release notes remain under `release_notes/` as the landing record — they are
history and are never pruned. Use Git history only when a current issue
requires historical investigation.

## Reading these documents

Treat every factual claim here as needing confirmation against current code
before you act on it. Six separate items were found stale in a single day:
work recorded as pending had already landed, counts were an order of magnitude
off, and one described a regression that the current implementation cannot
produce. Confirm the path, the symbol and the number, then proceed.
