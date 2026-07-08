# KPD Memo: Documentation Cleanup

Date: 2026-07-08
Owner: Dex
Audience: KPD
Status: memo only; no implementation requested from KPD unless 대표님 asks.

## Summary

Dex cleaned the development documentation surface. This was docs/archive hygiene
only, not a product-code change.

- Active `docs/agent_communication/sentinel/handoffs/` now keeps only current
  2026-07-08 KPD/Dex packets plus this memo.
- Older KPD/Jammini/review handoff packets moved to
  `docs/archive_legacy/handoff_packets_20260708/`.
- Old agent-routing docs, Jammini history, iOS sentinel state, and standing
  role cards moved to `docs/archive_legacy/agent_communication_20260708/`.
- 2026-06 `NLE_C*CHECKPOINT` docs moved from `docs/nle_engine/` to
  `docs/archive_legacy/nle_checkpoints_20260708/`.
- The old next-chat prompt moved to
  `docs/archive_legacy/root_docs_20260708/NEXT_CHAT_PROMPT_20260628_v01_00_19.md`.
- `docs/README.md`, `docs/agent_communication/README.md`,
  `docs/agent_communication/sentinel/handoff.md`, `docs/nle_engine/README.md`,
  `docs/release_notes/README.md`, and `docs/archive_legacy/README.md` were
  updated to reflect the current `01.00.71 (128)` / manual-KPD operating model.

## Removed Junk

- Deleted ignored `.DS_Store` files.
- Deleted regenerated local temp logs:
  - `ios/build_raw.log`
  - `ios/test_raw.log`
  - `ios/test_unit.log`
- Preserved proof logs under `Reports/` and `ios/Reports/`.

## KPD Handling Notes

- Treat `AGENTS.md`, `docs/planning_queue/ACTION_ITEMS.md`, and current owner
  files as live source of truth.
- Treat anything under `docs/archive_legacy/` as historical context only unless
  Dex/owner explicitly reactivates it.
- Do not use archived `DEX_AGENT_ROUTING.md`, `cooperation.md`, or
  `jammini_history.md` as current operating policy; AGENTS now owns the manual
  KPD contract.
- If reviewing the cleanup, expect many path moves. Because Dex intentionally
  left changes unstaged, `git status` may show old paths as `D` and archive
  paths as `??`; evaluate them as document relocations.
- Validation already run by Dex:
  - `git diff --check`
  - `git diff --cached --check`
  - active-doc search for stale handoff/NLE/next-chat paths
  - `.DS_Store` and temp-log absence checks

## Explicit Non-Scope

- Existing dirty Swift files are not part of this docs cleanup.
- No broad simulator, build, device proof, release, commit, or push was claimed
  for this docs-only cleanup.
