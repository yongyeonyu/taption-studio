# Codex x Antigravity Cooperation

Compact collaboration contract for Taption. The full pre-compaction version is
archived at
`docs/archive_legacy/live_doc_full_snapshots_20260628/cooperation_full.md`.

## Ownership

- Dex/Codex owns final implementation, patch safety, validation, commits,
  pushes, release steps, and owner-facing reports.
- Jammini/Antigravity owns bounded support only: code search, file-scoped
  review, QA skepticism, UI/workflow drafts, and handoff prep.
- KPD/Claude Code is a local bounded support delegate routed through
  `docs/agent_communication/scripts/cpd_delegate.sh`. It returns stdout to the
  Dex wrapper, which writes the physical handoff file.
- Jammini and KPD output is advisory until Dex reads it and marks it as
  `채택`, `수정채택`, `보류`, or `폐기`.

## Default Flow

1. Dex reads `AGENTS.md`, `docs/planning_queue/ACTION_ITEMS.md`, and the nearest
   owner files.
2. For non-trivial work, Dex delegates a narrow support slice first unless there
   is a clear reason to keep it direct.
3. Jammini or the KPD wrapper writes a physical packet under
   `docs/agent_communication/sentinel/handoffs/*.md`.
4. The delegate route prepends a pointer to
   `docs/agent_communication/sentinel/handoff.md` without overwriting existing
   content.
5. Dex inspects the handoff file, classifies it, implements or edits as needed,
   then verifies.

## Hard Boundaries

Do not delegate these without explicit owner/Dex approval:

- final patch application or final validation
- release, commit, push, TestFlight, App Store, AdMob, StoreKit, payment, tax,
  legal, account, API key, or credential work
- broad implementation, speculative rewrites, wide folder moves, save/load
  format changes, subtitle timing semantics changes
- visible UI/UX decisions not requested by the owner

Taption-specific defaults:

- User-visible app strings stay English.
- Preserve unrelated dirty worktree changes.
- Connected iPad proof beats simulator proof when device validation is in scope.
- Use simulator only when no real device is available or the owner asked for it.
- Latest user request beats older queue wording.
- Current code and fresh logs beat old plans.

## Signals

Jammini chat signals are useful but not authoritative. KPD has no chat route by
default; its stdout is captured into a physical handoff file.

- Allowed short signals: `ACK`, `WORKING`, `DONE`, `BLOCKED`.
- Reliable source of truth: physical handoff files.
- Required final marker in returned files: `DEX_REVIEW_READY`.
- Root conversation `WORKING` noise should not be treated as proof.

## Debugging Discipline

For unknown-cause bugs:

1. reproduce or collect fresh logs first
2. keep at least three plausible hypotheses alive
3. run the cheapest test that separates them
4. patch only after evidence points to the cause
5. rerun the exact user-facing path after the fix

For implementation:

- keep scope narrow
- prefer owner files and existing patterns
- validate cheapest-first: diff/static check, focused tests, build, device proof
- if verification is skipped, say exactly why

## Helper Commands

```bash
docs/agent_communication/scripts/jammini_watchdog.sh --status
docs/agent_communication/scripts/jammini_watchdog.sh --handoff-probe
docs/agent_communication/scripts/jammini_delegate.sh --bootstrap --dry-run
docs/agent_communication/scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
docs/agent_communication/scripts/jammini_delegate.sh --stop
docs/agent_communication/scripts/cpd_delegate.sh --status
docs/agent_communication/scripts/cpd_delegate.sh --probe
docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "changed files" --request "false confidence risk만 검토"
```

`--bootstrap --dry-run` only renders the prompt. It is not route proof. Use
`--handoff-probe` when the physical route is uncertain.

## Stop Commands

- `잼민이 멈춰`: stop the current delegated work.
- `잼민이 하던 일 모두 취소`: stop current work, queued follow-ups, and
  auto-continuation.
