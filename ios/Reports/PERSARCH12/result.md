# PERSARCH12 — Personalization AI architecture in idea.md, docs refresh, handoff cleanup

Owner, 2026-12-01: (1) "아키텍쳐 설계해서 idea.md에 추가" for `PERS1201A01`,
location chosen `docs/planning_queue/idea.md`; (2) "handoff, 폴더 확인 후
완료되었으면 폴더 삭제"; (3) "docs 안에 있는 모든 개발문서 업데이트".
Documentation only: no app source, build, device, relay or upload.

## 1. idea.md

- New `docs/planning_queue/idea.md`, section 1: structure diagram, three trust
  boundaries, component/owner table, eight-step data flow, stage order with
  the no-network stages first, eight risks with recommendations, the owner's
  open choices. The bridge directive stays the specification and stays in
  `pickle-bridge/inbox/` (start signal "PERS1201A01 착수").
- Source check against the directive (file level):
  - Already in source, not named by the directive:
    `WordCorrectionRecognitionBaseline` (recognition baseline) and
    `CorrectionSuggestionAccumulator` (repeated-edit promotion).
  - Out of date in the directive: "no transport code, no Keychain". Phase 1
    BYOA is in `main` (`c00406c87`): `ExternalAITransport`,
    `ExternalAIClaudeTransport`, `ExternalAICredentialStore`,
    `ExternalAIConsentStoring`.
  - Confirmed: `TaptionSubtitleLearningKit` (20 files),
    `tools/subtitle_learning_trainer/`, the artifact proposal runtime,
    `minimumTrainingExamples = 20`.
- Every file and symbol named in idea.md was grepped in the tree (`names.log`).

## 2. handoff/ removed

- `handoff/00.03.10-314…` and `…11-315…`: summaries say the cycle completed
  (2026-10-11). `handoff/00.03.71-377…`: "not installed (superseded by 378)".
  No open cycle, so the folder was deleted in the main checkout.
- 20 tracked files show as deletions (not staged); the 377 folder was
  git-ignored. The iPad backup it pointed to is untouched:
  `/Volumes/QUEHDR1125/backup/HND0371377-ipadpro-20261127T170342Z`.
- Copies inside `.claude/worktrees/*` belong to other worktrees and were left.

## 3. docs/ refresh

| File | Change |
|---|---|
| `README.md` | idea.md owner row; monetization row wording; handoff note |
| `planning_queue/ACTION_ITEMS.md` | `FEAT-032` (design only); App Store Connect state under `PV-004`; "first public release" wording |
| `planning_queue/test.md` | candidate state 384; `PV-004` owner checklist; TestFlight install line; owner submits on the web |
| `product_behavior/MONETIZATION_AND_HELP_POLICY.md` | price set Free; privacy label is diagnostics-not-linked; Help line |
| `product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md` | Phase 1 is in `main`, not on a branch |
| `product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md` | "first public release" wording |
| `project_reference/TESTFLIGHT_PIPELINE.md` | App Store eligibility (`testFlightInternalTestingOnly`), version attach, stack-gate DerivedData note |
| `project_reference/VERSIONING.md` | same-version re-export, App Store version string |
| `project_reference/COMPATIBLE_DEVICES.md` | first public release wording |
| `project_reference/CODEMAP.md` | TestFlight/App Store delivery row; stripes note |

Read and left unchanged (no drift found by grep for price, build numbers,
privacy label, handoff): `PRODUCT_DEFINITION.md`, `SUBTITLE_*`, `KEYBOARD_*`,
`EDITOR_INPUT_CALLBACK_VISIBILITY.md`, `CUT_ANALYSIS_LEVEL_CONTRACT.md`,
`FEATURE_BOUNDARIES.md`, `boundaries/*`, `VALIDATION.md`,
`RELEASE_v00.03.77.md` (already says 384). These were not read line by line.

## Evidence

- `validate_documentation.py` and `inventory_app_brand.py --check`: see
  `checks.log`.

## Later the same turn

- Owner: "planing queue 폴더 안에는 action item만 남기고 삭제". The idea.md
  content moved to `docs/product_behavior/PERSONALIZATION_AI_DESIGN.md`
  (sections renumbered 1–10); the open test.md checklist moved into the last
  section of `ACTION_ITEMS.md`; both files were deleted and the references in
  `docs/README.md`, the release note, `validate_documentation.py`,
  `taption-resume-work`, `taption-maintain-docs`, `pickle-bridge/README.md` and
  `AGENTS.md` were re-pointed. Rows above that name idea.md or test.md
  describe the state before this step.

## Remaining

- Not committed. The owner's choices in idea.md 1.9 are open.
- `.agents/skills/taption-resume-work/SKILL.md` still tells a resuming session
  to read the newest `handoff/*/summary.md`; with no folder it finds nothing.
  Skill files were outside this request.

## AGENTS.md and DESIGN.md (same turn, 2026-12-01)

- `AGENTS.md` rewritten: every earlier rule kept, each with its reason; new
  "How to work here" section (act then report, multiple-choice asks, grounded
  claims, parallel tool use); `ACTION_ITEMS.md` named as the only planning
  file; App Store Connect rules added. The agent-model rule is unchanged.
- `DESIGN.md`: added "FINALiER: how to use this file" before "Overview"
  (where the app's look lives, what may be taken from a reference, rules a
  reference never overrides, how to apply a change, how to replace the
  reference). The Linear analysis below it is unchanged.
- Checks after all edits: `git diff --check` clean;
  `validate_documentation.py` "Documentation OK: 152 repository Markdown
  files, 96 local links, 9 repository skills, 3 agent wrappers";
  `test_validate_documentation.py` 7 tests OK.
  `inventory_app_brand.py --check` exits 1 with `user_visible_total: 27`
  (12 catalog, 4 Swift visible, 11 Swift filenames). Those are app-source
  counts; this turn changed no Swift or catalog file, so it is not from this
  work, and it stays open as a separate item.
- Not run: `npx @google/design.md lint DESIGN.md` (would download and run a
  package). The design session's branch `design/finalier-raycast` carries its
  own untracked `DESIGN.md`; when it merges, the new top section must be kept.
- Nothing is committed.

## Phased development plan (2026-12-01, later)

- `docs/planning_queue/` holds only `ACTION_ITEMS.md` (checked with `ls`);
  `test.md` and `idea.md` were merged earlier this day, so there was no other
  file to add.
- Added "Development plan by phase" as the first section of
  `ACTION_ITEMS.md`: the nine-step loop for any item, lessons from past runs,
  the stop-and-ask list, and Phases 0–7 with start condition, item IDs,
  ordered steps marked AGENT / OWNER / HANDS, and a done condition.
- Checked: every script it names exists in `ios/Scripts/`;
  `scrubFrameRange` / `candidates(_:coveredBy:)` exist in
  `PencilStrokeClassificationPolicy.swift`; sections 7 and 9 exist in
  `PERSONALIZATION_AI_DESIGN.md`. `validate_documentation.py`: OK (152
  files, 97 links). `git diff --check` clean.
- Not verified: the step descriptions for work not started yet (Phases 3–7)
  are plans, not tested procedures.
