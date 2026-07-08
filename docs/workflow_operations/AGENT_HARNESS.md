# Taption Agent Harness

## Purpose

This document adapts the useful LazyCodex-style agent harness idea to Taption
without importing external repo code, prompts, hooks, or installers.

Taption's local harness is the workflow that keeps agent work stateful,
planned, implemented in small owner-scoped patches, and closed only after
evidence exists.

## Source Boundary

- Use LazyCodex and related public agent-harness projects as source material for
  operating principles only.
- Do not copy external prompts, scripts, package layouts, generated templates,
  model-routing rules, or agent identities into this repo.
- Do not install or run an external harness inside this workspace unless the
  owner explicitly asks for that specific installation.
- Local instructions from the active Codex system/developer messages,
  `AGENTS.md`, and the Taption repo always win over outside workflow material.

## Harness Map

Taption implements the harness through existing repo files:

| Harness layer | Taption source of truth | What it controls |
| --- | --- | --- |
| Project memory | `AGENTS.md`, `docs/README.md`, `docs/project_reference/PROJECT_STRUCTURE.md`, `docs/project_reference/CODEMAP.md`, `docs/project_reference/term_mapping.md`, `docs/planning_queue/lesson_n_learned.md` | Bootstrap state, owner maps, naming, recurring mistakes |
| Planning | `docs/planning_queue/ACTION_ITEMS.md`, `docs/nle_engine/NLE_GOAL_PROTOCOL.md`, `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`, `docs/nle_engine/optimize.md`, `docs/agent_communication/sentinel/handoffs/*.md` | Live queue, NLE goal/execution protocol, archived NLE proof context, Jammini support packets |
| Execution | Owner source files, focused scripts under `ios/Scripts/`, dirty-worktree rules in `AGENTS.md` | Small scoped changes that preserve unrelated work |
| Review | Jammini physical handoffs plus Dex adoption decision | Support review, risk notes, defer/accept calls |
| Verified completion | `docs/quality_validation/VALIDATION.md`, `docs/quality_validation/test_case.md`, `docs/quality_validation/test_result.md`, `ios/Reports/` | Focused tests, builds, logs, snapshots, skipped-proof disclosure |
| Handoff | `docs/workflow_operations/HANDOFF.md`, `docs/planning_queue/complete_action_item.md` | Next-session continuity and completed queue history |

## Complete NLE Goal Harness

When the owner sets the goal to "complete NLE transition", the permanent
protocol is `docs/nle_engine/NLE_GOAL_PROTOCOL.md`. Long-running execution, clean
checkpoint commits, simulation gates, sleep prevention, and AV1 codec-lane
execution are governed by `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`.

- When the owner says this is now the active finish-this goal, use
  `NLE_TARGET_RUN` from `docs/nle_engine/NLE_GOAL_PROTOCOL.md` as the top-level goal
  packet. The run must create the C0 required explorer set from
  `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md` before broad implementation.
- Parallelize by NLE owner lane, not by vague feature label.
- Every lane packet must include lane id, allowed files, forbidden files,
  current owner-requested UX baseline, expected evidence, and stop condition.
- Dex remains root coordinator, final implementer, verifier, merge arbiter, and
  owner-facing reporter.
- Jammini remains bounded support and must provide physical handoff proof before
  its output is treated as evidence.
- Codex subagents may research, review, or draft disjoint patches, but they do
  not own final landing, release, commit, push, or TestFlight/App Store actions.
- If two lanes touch the same owner file or produce incompatible architecture
  claims, stop parallel execution and serialize the merge under Dex.
- Current code and fresh device/log proof beat old plans, walkthroughs, or chat
  claims.
- For one-shot migration runs, begin with a clean worktree, start the
  `caffeinate` guard, checkpoint each owner lane with validation, commit/push,
  and return to a clean worktree before continuing.

## Fixed Review Agents

Taption keeps the standing review roles as local role cards under
`docs/archive_legacy/agent_communication_20260708/sentinel_agents/`.

| Agent | Role card | Default viewpoint |
| --- | --- | --- |
| `한결` | `docs/archive_legacy/agent_communication_20260708/sentinel_agents/hangyeol.md` | Architecture, rollback safety, state ownership, async/resource lifetime |
| `서린` | `docs/archive_legacy/agent_communication_20260708/sentinel_agents/seorin.md` | QA skepticism, fixture truth, missing proof, false confidence, device edge cases |
| `유진` | `docs/archive_legacy/agent_communication_20260708/sentinel_agents/yujin.md` | Editor workflow, subtitle-editing trust, interaction clarity, visual density |

These are review/support agents by default. They do not own final source edits,
validation, release, commit, push, TestFlight, App Store, account, payment, tax,
or legal decisions. Dex may delegate bounded review packets to them and must
classify the returned handoff as accepted, accepted with edits, deferred, or
rejected before using it.

## Work Size Gates

### Tiny Answer Or Command

- Answer directly or run the single requested command.
- No new plan file update is needed unless the command changes repo state.

### Single Owner Patch

- Read only the closest owner files.
- Add a short active handoff or update `docs/planning_queue/ACTION_ITEMS.md` if code or durable docs will change.
- Run `git diff --check` and the smallest relevant focused proof.

### Unknown-Cause Bug

- Record at least three competing hypotheses before changing code.
- Use the cheapest measurement first: latest log, fixture, targeted unit test,
  or attached artifact.
- Keep disproven signals in the write-up so the causal chain is auditable.

### Multi-Track Or Long-Running Work

- Maintain live action items in `docs/planning_queue/ACTION_ITEMS.md`. Keep
  `docs/nle_engine/optimize.md` as historical proof/design context only.
- For complete NLE work, also maintain the goal/phase/evidence rules from
  `docs/nle_engine/NLE_GOAL_PROTOCOL.md`.
- Delegate a bounded review or research slice to Jammini when useful.
- Update plan status as each evidence gate completes.
- Do not claim done until the requested behavior has proof or the skipped proof
  is named plainly.

### Release Or Distribution Work

- Keep archive/export/upload proof separate from connected-device behavior
  proof.
- Validate version files with `cd ios && Scripts/validate_version.sh`.
- Update release notes and `docs/quality_validation/test_result.md` in the same batch.

## Completion Contract

Before reporting completion, check:

1. The current request is answered, not an older queue item.
2. Unrelated dirty files were not reverted or silently included.
3. `git status --short` and `git diff --stat` were inspected.
4. `git diff --check` passed for repo changes.
5. The narrowest relevant test, build, log, or docs validation ran.
6. Any skipped simulator, device, TestFlight, or account proof is explicitly
   reported.
7. If Jammini was used, the physical handoff was adopted, modified, deferred,
   or noted as not received.

## Evidence Tiers

Use the smallest tier that proves the requested change:

| Tier | When to use | Minimum evidence |
| --- | --- | --- |
| Tier 1 local patch | Docs-only changes, single-owner fixes, narrow refactors | `git diff --check` plus a focused script or unit test |
| Tier 2 handoff or merge prep | Multi-file behavior changes or ownership moves | focused unit suite, relevant simulator build/test, updated docs |
| Tier 3 release | Version bump, TestFlight, App Store, device-facing release | version validation, archive/export/upload proof, connected-device proof when requested |

Do not promote a task to a higher tier just because another workflow document
mentions it. Promote only when the current owner request or blast radius needs
that proof.

## Local Diagnostics Equivalent

Taption does not need external hook machinery for this baseline. Use local
deterministic checks first:

- `ios/Scripts/check_agent_harness.sh` for harness documentation wiring.
- `ios/Scripts/validate_version.sh` for release version consistency.
- `ios/Scripts/check_local_fixtures.sh` for local media fixture readiness.
- `docs/agent_communication/scripts/jammini_watchdog.sh --status` for Codex/Jammini routing.
- `git diff --check` for whitespace and patch hygiene.
- Focused Xcode test or build commands from `docs/quality_validation/VALIDATION.md` when source
  behavior changes.

Do not add build-phase hooks, always-on diagnostics, or external harness
installers without explicit owner approval. Those change developer workflow and
must be planned as a separate task.

## Change Policy

- UI/UX or product behavior changes require explicit owner approval.
- Performance-only refactors must preserve visible behavior unless the owner
  directly requests otherwise.
- External workflow experiments must start as docs-only plans before touching
  scripts or agent configuration.
