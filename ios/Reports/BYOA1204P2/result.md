# BYOA phase 2 (FEAT-028): batch polish

**Status:** code and tests done; never seen on screen, never used with a real
key. The AI tab stays closed in Release. Not committed.

- Core: `ExternalAIPolishTask`, `ExternalAIPolishCoordinator`,
  `ExternalAIClaudeTransport+Polish`.
- UI: `ExternalAIPolishSession`, `ExternalAIPolishSectionView`,
  `ExternalAIPolishStrings`, in the AI settings Providers tab.
- Accepted changes go through `applySubtitleBulkTextEdits`: one Undo.
- Polish requests wait up to 180 s (connection check: 20 s).
- Leaving the screen stops later sends. A request already sent may finish.

## Evidence (simulator, 2026-12-04)

- `sim1204byoa`: 71 of 71 passed in 5 suites, including one Undo on a real
  `ContentViewModel`.
- `sim1204neg` (core, 4 changes) and `sim1204byoaneg` (session, 5 changes):
  a test failed for each; passed again after restore.
- Localization check and policy audit: pass.
- iPad test build with this code: succeeded 03:07 KST; not run.

## Remaining

- See the screen. The simulator access request got no answer (owner asleep).
- Real Claude key check (owner types the key), refusal fallback, Help, privacy
  answers and review notes before the AI tab opens.
- The document passed is `timelineSubtitles`; not checked when that is empty.
