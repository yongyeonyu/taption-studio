# STRGBD1206 — Settings storage breakdown (every model and data line)

Owner request 2026-12-06 (project chat, with a Settings > System screenshot):
the iPad shows FINALiER at 5.99 GB, but Settings only shows Temporary Files
302.8 MB and Recognition Model Storage 1.27 GB. "Show every model's size."

## Cause

- The app bundle is small: build 385 archive `Taption.app` 108 MB, IPA 96 MB.
- Settings > System had two storage rows and each covers one owner only:
  reclaimable temporary/cache files, and installed Whisper models. Translation
  models (Qwen, `Application Support/AIModels`), the speaker model, the Hub
  tokenizer folder, the Core ML compile cache when it is not reclaimable,
  projects in Documents and the rest of Library were on no row, so the rows
  could not add up to the system figure.

## Solution

- `Core/Common/Diagnostics/AppStorageBreakdown.swift`: read-only scanner. Walks
  the bundle, Documents, Library and tmp once and assigns each file to its most
  specific line (model folder > model root > Core ML cache > Caches > ...), so
  nothing is counted twice and the lines add up. Allocated size, like the
  system. Never deletes.
- `UI/Release/Features/StorageBreakdown/`: `StorageBreakdownCoordinator` builds
  the request from the model owners' own path functions (Whisper current and
  legacy, Qwen, speaker model, Hub root) and measures off the main actor;
  `StorageBreakdownCard` renders the total and one line per entry.
- Settings > System shows the card under Recognition Model Storage. It measures
  on open and again when the cache usage, the Whisper summary or the local
  model install state changes.
- Copy: ten keys in `Language/screens/settings.json` (English source, Korean).
- No state added to `ContentViewModel`; no delete path added or changed.

## Acceptance criteria

1. Every installed Whisper, Qwen and speaker model has its own line with its
   catalog name and size; a model that is not installed has no line.
2. App, model support files, Core ML compile cache, caches, temporary files,
   projects and documents, other app data each have a line; a total is shown.
3. The total is close to the app size iPadOS Settings reports.
4. Opening Settings stays immediate (scan is off the main actor).

## Evidence

- Scanner logic compiled alone (`swiftc`, macOS) against a temporary container
  and run: each file landed on the expected line, legacy and current model
  folders merged, total equal to the independent sum.
- `python3 ios/Scripts/build_localization.py check`: pass.
  `validate_documentation.py`: pass.
- Focused simulator run 2026-12-08 on `origin/main` 195733aaf plus this patch
  (worktree, kit `bbd4cde` exported clean), iPad simulator
  E71E995E-2FB2-4962-B819-04BAB4362268, `xcodebuild test` Debug:
  `** TEST SUCCEEDED **`, 21 tests in 3 suites passed. xcresult lists
  `AppStorageBreakdownTests` 6/6 passed (every test by name),
  `UXDC1AffordanceTests` 12/12 (pins the storage rows' source slice),
  `UXDC4SettingsCompactWidthTests` 3/3.
- New code, not a fix: the tests do not compile without it, so no
  fix-disabled run applies.

## Remaining gates

- Physical iPad: open Settings > System, compare the total with iPadOS
  Settings > General > iPad Storage > FINALiER (criteria 1-4). Not done.
