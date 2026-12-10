---
name: taption-maintain-docs
description: Create, audit, reorganize, or update Taption development documentation, AGENTS.md, repo-local skills, ACTION_ITEMS, CODEMAP, validation/version rules, product contracts, release notes, and handoff documentation. Use when reducing agent context, removing stale or duplicated history, moving procedures into SKILL.md, or keeping documentation mechanically verifiable.
---

# Maintain Taption documentation

## Route information to one owner

- `AGENTS.md`: always-on repository invariants, safety and skill routing only.
- `.agents/skills/*/SKILL.md`: reusable task procedures.
- `.claude/agents/*.md`: Claude role/tool/model compatibility wrappers that
  point to repository skills instead of copying procedures.
- current request and current-session evidence: immediate shift work and label
  risk; do not create a repository handoff file for transient state.
- `docs/planning_queue/ACTION_ITEMS.md`: the only planning file (owner,
  2026-12-01; no `test.md`, `idea.md`, root queue or per-chat handoff). Durable
  unfinished work and the current release plan, a few lines per item with a
  pointer; its last section is the owner's checklist of remaining work and
  physical-device tests by device, where a line is deleted when its proof is
  recorded.
- Unshipped designs: a design record in `docs/product_behavior/`
  (`EXTERNAL_AI_CONNECTION_DESIGN.md`, `PERSONALIZATION_AI_DESIGN.md`), with
  one `ACTION_ITEMS.md` item pointing to it.
- `docs/project_reference/CODEMAP.md`: current source owners and focused tests.
- `docs/help_backlog.md`: per-feature notes for the final Help rewrite; each
  thread appends its section and corrects its status line when it merges.
- `docs/quality_validation/VALIDATION.md`: proof definitions and current gates.
- `docs/project_reference/VERSIONING.md`: version contract.
- `docs/product_behavior/`: current product contracts.
- active release note: one candidate's changes and required gates.
- skill `references/`: task-specific research policy, legal provenance and
  machine-readable agent/audit inputs.
- `ios/Reports/` and `handoff/`: generated/run evidence.
- Git: completed review and implementation history removed from current docs.

Do not duplicate an item between owners. When a rule is needed in a second
place, link to its owner instead of restating it. Rule owners that are easy to
duplicate: build lock, work volume and Xcode flags → `taption-validate-change`;
shared-device queue, device data and media transfer → `taption-device-handoff`;
upload, credentials and `altool` verdicts → `TESTFLIGHT_PIPELINE.md`; Git
staging → `AGENTS.md`.

## Keep always-on context small

- Retain in `AGENTS.md` only rules that must apply before a skill can trigger.
- Move sequential, task-specific workflows into one focused skill.
- Keep each skill description precise enough for implicit triggering.
- Keep the skill body imperative, concise and under 500 lines.
- Prefer existing deterministic repository scripts over copied command
  explanations.
- Do not create auxiliary skill READMEs, changelogs or setup notes.

Repository skills live at `.agents/skills/<skill-name>/SKILL.md`. Add matching
`agents/openai.yaml` UI metadata and keep each skill focused on one user goal.

## Remove history from current docs

- Delete completed implementation diaries, dated incident timelines, old build
  comparisons and superseded designs from core docs.
- Preserve legal provenance, active release metadata, live unfinished gates and
  evidence required to reproduce a current result.
- Keep per-run benchmark results in `ios/Reports/`; the timeline skill's
  `references/benchmarking.md` owns only the method and acceptance contract.
- Do not create per-chat handoff files or completed-item ledgers.

## Keep the docs tree bounded

- `docs/release_notes/` contains exactly the note matching
  `AppVersion.current`; Git retains earlier candidates.
- Do not put generated images, design experiments, logs, benchmark output or
  validation fixtures under `docs/`.
- Put reusable executable procedures in `SKILL.md`.
- Put task-specific policy matrices and legal/research provenance under the
  selected skill's `references/` directory.
- Keep `CODEMAP.md` as a routing map, not an implementation narrative.
- `FEATURE_BOUNDARIES.md` holds the shared ownership rules and the index;
  feature sections live by area under `docs/project_reference/boundaries/`.
  Add a new feature section to the matching area file and keep the index row
  accurate.
- Keep `ACTION_ITEMS.md` as named unfinished outcomes, not a repeated product
  contract, implementation diary or device-operation manual. When an item's
  source work lands, move the lasting design rules into the matching
  `boundaries/` file and leave only the open gates.

## Edit safely

- Start from `git status --short --branch` and preserve unrelated dirty work.
- Verify current paths and symbols before changing prose.
- Use the available patch/edit tool; do not rewrite a file you have not read.
- Before deleting a claim, check it against current source with `rg`; when
  unsure, keep it.
- Update a core document only when its current contract or routing changes.
- Do not run Xcode for documentation-only changes.

## Validate

Run:

```bash
git diff --check
PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py
```

If version or the active release note changed, also run
`cd ios && Scripts/validate_version.sh`.

`validate_documentation.py` checks required skill frontmatter, UI metadata,
default prompts, reference files and Claude wrapper routes. Keep this
repository validation self-contained; do not require a globally installed
skill validator.

Report documentation, application build, device install and runtime behavior as
separate facts.
