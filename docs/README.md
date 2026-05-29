# Repository Docs

This repository currently contains one application workspace under
`iPadSubtitleEditor/`. The visible product is a SwiftUI/Xcode iPad/iPhone
subtitle editor named Taption, not the desktop Python/PyQt app described
in some external prompts.

This `docs/` folder is the repo-level router for future Codex sessions. It does
not replace the product-specific documents inside `iPadSubtitleEditor/`; it
explains how to find them, how to validate safely, and how to leave a clean
handoff.

## AI agent read order

1. `iPadSubtitleEditor/AGENTS.md`
2. `iPadSubtitleEditor/ACTION_ITEMS.md`
3. `iPadSubtitleEditor/test_case.md` (current QA equivalent; `check_list.md` is not present in this repo)
4. `iPadSubtitleEditor/FILE_STRUCTURE.md` (current structure map; `File_structure.txt` is not present in this repo)
5. `docs/README.md`
6. `docs/PROJECT_STATE.md`
7. `docs/FEATURE_REGISTRY.md`
8. `docs/ARCHITECTURE.md`
9. `docs/VALIDATION.md`
10. `docs/HANDOFF.md`

After that, use `iPadSubtitleEditor/README.md`, `iPadSubtitleEditor/CODEMAP.md`,
`iPadSubtitleEditor/test_result.md`, and the relevant files under
`iPadSubtitleEditor/Docs/` and `iPadSubtitleEditor/Reports/`.

## Stable project docs

These are the durable project docs that future sessions should treat as source
of truth unless a newer document explicitly supersedes them:

- `docs/*.md`: repo-level routing, validation, and handoff guidance
- `iPadSubtitleEditor/README.md`: product summary and common commands
- `iPadSubtitleEditor/AGENTS.md`: operating rules for this app workspace
- `iPadSubtitleEditor/ACTION_ITEMS.md`: single execution queue with remaining work only
- `iPadSubtitleEditor/complete_action_item.md`: completed queue archive for later reference
- `iPadSubtitleEditor/CODEMAP.md`: owner-file navigation map
- `iPadSubtitleEditor/FILE_STRUCTURE.md`: intended layer boundaries
- `iPadSubtitleEditor/test_case.md`: QA policy and validation expectations
- `iPadSubtitleEditor/Docs/*.md`: roadmap, policy, release-prep, automation, and compatibility docs
- `iPadSubtitleEditor/RELEASE_*.md`: release checkpoints

## Internal or temporary material

These files or directories may be useful during development, but they are not
the durable public project map:

- `iPadSubtitleEditor/temp_action_item.md`: scratch backlog summary, not the main queue
- `iPadSubtitleEditor/Reports/Logs/`: generated logs
- `iPadSubtitleEditor/Reports/Snapshots/`: generated screenshots
- `iPadSubtitleEditor/Reports/Archives/`: generated archives
- local simulator/device outputs that are already ignored by Git

Do not add new scratch notes, local artifacts, or one-off planning files at the
repo root. Keep temporary work in ignored space.

## Before coding

An AI agent must:

- read the documents above in order
- confirm that code changes belong in `iPadSubtitleEditor/`, because the repo
  root is mainly a wrapper plus docs
- identify the owning feature and owner files before editing
- inspect current behavior and existing tests instead of inferring from names
- avoid broad refactors or opportunistic cleanup
- decide the validation plan before editing
- update `docs/HANDOFF.md` before finishing meaningful work

For code navigation, start with `iPadSubtitleEditor/CODEMAP.md`, then inspect
the smallest owning files and tests with `rg` before editing.

## Temporary working memory

`.codex_work/` may be used as local Codex scratch space for temporary notes or
intermediate artifacts, but it must not be committed.
