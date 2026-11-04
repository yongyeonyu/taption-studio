# AVTPCK1104 — FEAT-022 Custom AI Avatar Pack, items 1 to 3

Date: 2026-11-04. Branch `main`, not committed. Simulator proof only; no physical
device was touched.

## Cause

FEAT-022 had only its foundation: the strict 1,800-by-1,800 5-by-5 sheet path,
content-fingerprint versions and project embedding. There was no import for a
square of another size, no library contract beyond "sync a Talking PNG", and the
`AvatarCharacters` working copy was replaced with a single `replaceItemAt` after
the generation commit, which left no record a relaunch could finish or discard.

## Solution

### Item 1 — arbitrary-square import and normalization

`ios/Taption/Core/Common/Utilities/SpeakerAvatarSheetNormalizer.swift`

- `loadSource`: file size <= 64 MB and declared pixel side <= 8,192 are checked
  from ImageIO properties before any decode; EXIF orientation is applied and the
  decode is bounded to 1,800 px through `CGImageSourceCreateThumbnailAtIndex`
  (a 4,000 px source materializes at 1,800). Width and height may differ by 2 %
  (center-cropped); anything else is `notSquare`. Sides under 100 px are refused.
- `render`: the oriented square is split into logical 5-by-5 cells; every cell is
  drawn clipped into its 360 px production cell with `SpeakerAvatarSheetAdjustment`
  (scale 0.5 to 2, X/Y -180 to 180 production px, `identity` = reset) applied
  about the cell center; a replacement image is aspect-fitted into its cell.
  Nothing bleeds into a neighbor.
- `diagnostics`: per tile populated / touches the 2 px cell edge / outside the
  radius-174 circle / subject bounds; sheet-level transparent-background check and
  Talking tile 1 presence. The output always goes through the unchanged
  `SpeakerAvatarPackValidator`, and the pack is created by the existing
  `SpeakerAvatarImageSheetStore.importPack`, so identity stays
  `image-sheet-<name hash>` / version = content fingerprint.

### Item 2 — `.taptionavatar` library contract

`ios/Taption/Core/Common/Utilities/SpeakerAvatarPackLibrary.swift`

- `SpeakerAvatarPackFile`: fixed-role container (magic `FNLRAVTR`, LE version 1,
  header JSON <= 64 KB with the pack manifest and SHA-256 + byte count per sheet,
  Talking PNG, Expression PNG, each <= 64 MB). Decode checks every length before
  reading, hashes, schema 1, fixed sheet names, ASCII-safe identifiers, re-validates
  both sheets, requires the tile lists to match and the version to equal the
  content fingerprint of the carried bytes. There are no entry names, so no path
  can be expressed; no field is read as a URL.
- `SpeakerAvatarPackLibrary`: rename (manifest display name only), duplicate
  (`avatar-pack-<uuid>` character, same version), delete (pack directory plus the
  synced Talking/Expression PNGs of an image-sheet pack), export
  (`<Display Name>.taptionavatar`, free-space check), import (identity kept,
  source identifier rewritten to `avatar-pack:` so the folder sync cannot remove
  it; an identical pack is a no-op).
- `SpeakerAvatarPackStore.installValidatedPack` / `updateDisplayName` and
  `SpeakerAvatarImageSheetStore.removeUserSheets` / `isImageSheetSource` are the
  only store additions.

### Item 3 — recoverable `AvatarCharacters` transaction

`ios/Taption/Core/Common/Project/SpeakerAvatarProjectAssetStore.swift`

- `commit` writes `.AvatarCharacters.commit-<id>.json` (staged and parked
  names) after the generation is committed, parks the previous directory as
  `.AvatarCharacters.old-<id>`, moves the stage in, removes the parked copy,
  removes the journal. `CommitStep` names the four states a crash can leave.
- `recoverInterruptedCommits(projectURL:)` runs before every `stage` and every
  `restore`: a journal is finished (idempotent `finishCommit`), a parked copy with
  no live directory is restored, orphan stages not held by this process are
  removed, unreadable journals are dropped. In-flight stages are tracked in a
  process-local set so recovery never deletes a save that is still running.
- `FinalierProjectStore` is unchanged: the package generation stays the only
  truth; `materializeWorkingSet` on open rebuilds the working copy from blobs.
  No `.finalier` schema or `FinalierProjectFormatKit` change was needed.
- DEBUG seam `commitInterruption` stops the commit after a chosen step with no
  cleanup (models power loss).

### Popup

`ios/Taption/UI/Release/Features/AvatarPack/` (state, coordinator, view, strings),
bridge `ContentViewModel+AvatarPackManager.swift`, rows in `ProjectMenuPopupView`
and `PhoneMoreMenuPopupView`, overlay mounted in `ContentView` through
`.taptionPresentAvatarPackManager` (no new `EditorCanvasView` stored property).
Copy in `Language/screens/avatar_pack.json` (English + Korean), resources
regenerated with `build_localization.py write` / `check`.

## Found and fixed on the way

`SpeakerAvatarPackStore.defaultBaseDirectoryURL()` used `Application Support/FINALiER/AvatarPacks`
while `FinalierProjectPaths` creates `Application Support/Finalier/`. Once that folder
existed, Foundation refused to create intermediates under the other spelling
(`NSPOSIXErrorDomain 20, Not a directory`, reproduced in a throwaway probe test on the
iPad simulator), so every pack write ended in `failedToWritePack`; the shipping Style
panel importer hit the same path. The store now uses `Finalier` (same folder on the
case-insensitive device file system). `ReviewCommentStore` and
`SpeakerVoiceProfileLibrary` still spell `FINALiER`; `ReviewCommentStore` documents a
resolution fallback, the voice library was not checked (outside this scope).

## Acceptance criteria and evidence

All runs through the lock-holding `run_tests.sh` (SWIFT_VERSION 5, Lifetimes flags).
Unit xcresult: `ios/Reports/AVTPCK1104/unit-ipad.xcresult`, iPad 11 simulator
`52BE3304…`: 92 tests, 92 passed, 0 failed (`unit-ipad.log`). Suites and counts as
run: SpeakerAvatarSheetNormalizerTests 8, SpeakerAvatarPackLibraryTests 5,
SpeakerAvatarProjectAssetTransactionTests 3 (two parameterized over all four
`CommitStep`s), SpeakerAvatarLibraryStoreTests 32, SpeakerAvatarPerformanceTests 23,
TaptionAvatarPolicyBoundaryTests 3, FinalierProjectStoreTests 13,
TaptionArchitectureBoundaryTests 5.

| Criterion | Proof |
|---|---|
| Any square side imports and normalizes to a strict validated 1,800 sheet with the same populated tiles (500, 1,024, 1,800, 2,048, 3,000 px) | `anArbitrarySquareSheetBecomesAStrictValidatedSheetWithTheSameTiles` |
| EXIF orientation applied before the 5-by-5 split | `orientationMetadataIsAppliedBeforeTheLogicalSplit` (tile 1 lands in tile 5 under `.right`) |
| Scale and X/Y move every tile together, never bleed, reset restores, values clamp | `scaleAndOffsetMoveEveryTileAndResetRestoresTheSource` |
| Tile replacement fills only its cell and ignores the sheet adjustment | `aTileReplacementFillsOnlyItsCellAndIgnoresTheSheetAdjustment` |
| Diagnostics name cropped tiles, safe-circle breaches, opaque (JPEG) background, missing Talking tile 1 | `diagnosticsNameCroppedTilesSafeCircleBreachesAndOpaqueBackgrounds` |
| Untrusted sources bounded: > 64 MB, > 8,192 px (genuine 8,200 px gray PNG), garbage, non-square, < 100 px, directory, missing file; near-square cropped; 4,000 px decoded at 1,800 | `untrustedSourcesAreBoundedBeforeDecoding` |
| Strict 1,800 path unchanged: all built-in sheets validate identically and pass the normalizer at identity; a 1,000 px sheet is still refused by the strict validator | `strictBuiltInSheetsStillValidateIdenticallyAndPassThroughTheNormalizer`, plus the unchanged `SpeakerAvatarLibraryStoreTests` (32) |
| Normalized sheet imports through the image-sheet route with `image-sheet-` identity and fingerprint version | `normalizedSheetImportsThroughTheImageSheetStoreWithAFingerprintVersion` |
| `.taptionavatar` round trip keeps character, version, tiles and bytes; re-import no-op; sync never removes it | `exportedFileRoundTripsIntoASecondLibraryWithTheSameCharacterAndVersion` |
| Strict decode: garbage, truncation, trailing bytes, flipped sheet byte, newer version, oversized header length, oversized file, path in character id, version not the fingerprint, tile list mismatch, non-strict sheet, directory as URL; nothing installed | `untrustedPackFilesAreRejectedStrictly` |
| Rename keeps the character; duplicate is a new character with the same version; sync leaves both | `renameKeepsTheCharacterAndDuplicateCreatesANewCharacterWithTheSameVersion` |
| Deleting a library pack removes its user PNG, the sync cannot resurrect it, and a project that embeds it restores the exact version | `deletingALibraryPackRemovesItsUserSheetAndNeverBreaksAProjectThatEmbedsIt` |
| Migration: a legacy folder-synced pack survives rename / duplicate / export and its project reference resolves | `legacyImageSheetPacksKeepTheirIdentityThroughTheNewLibraryOperations` |
| Crash after each of the four commit steps leaves a journaled state; recovery converges to the new pack with no leftovers; idempotent; fresh library restores from the project copy | `aCrashAfterEveryCommitStepIsRecoveredToTheNewAvatarsWithoutLeftovers` (4 runs) |
| Orphan stages removed, in-flight stage kept, unreadable journal dropped, unjournaled parked copy restored, pre-journal failure leaves the live copy | `orphanStagingIsRemovedButAnInFlightStageAndAnUnjournaledParkedCopySurvive` |
| Through `FinalierProjectStore.publish`: generation 2 is committed with the new pack as a blob, the working-set commit is interrupted at each step, `open` + `restore` still yield the pack | `aCrashDuringTheWorkingSetCommitNeverLosesTheProjectAvatars` (4 runs) |
| Existing project/avatar/architecture suites unchanged | FinalierProjectStoreTests 13, SpeakerAvatarPerformanceTests 23, TaptionAvatarPolicyBoundaryTests 3, TaptionArchitectureBoundaryTests 5, all passed |
| Localization | `build_localization.py write` then `check`: "current AppUIStrings, SwiftUI literals, and Help are cataloged" / "catalog and generated app resources match" |

UI, `AvatarPackManagerUITests/testImportsAnArbitrarySquareSheetAdjustsAndSavesItToTheLibrary`
(start-ch2 real project, `TAPTION_AVATAR_IMPORT_SHEET_PATH` seam, every query scoped to
`popup.avatar_pack_manager`): opens from the Project menu (iPad) or phone More menu,
popup within the window, draft preview with "25 tiles filled, all inside the safe
circle", source line "1000 by 1000", full left-and-right offset flags all 25 tiles and
disables Save, tile 1 focus shows its status, Reset restores the clean state, a new
name is typed, Save reports "Sheet saved to the library." and exactly one new row with
that name appears, Close dismisses.

- iPhone 17 Pro `587D7D88…`: `ui-iphone.xcresult`, 1 test, 1 passed (`ui-iphone.log`);
  screenshots `shots-iphone/` (open, draft, draft-flagged, populated) checked: card
  fits the portrait width, controls readable, flagged circles in the warning color.
- iPad 11 `52BE3304…`: `ui-ipad.xcresult`, 1 test, 1 passed (`ui-ipad.log`);
  screenshots `shots-ipad/` checked (landscape, side-by-side preview and sliders).
- `ui-automation.jsonl` carries `avatar_pack_saved` with ids and counts only.

Disk: the run hit "No space left on device"; the regenerable compiler caches
`ios/build/DerivedData/ModuleCache.noindex`, `…/SDKExplicitPrecompiledModules` and
`~/Library/Developer/Xcode/DerivedData/SDKExplicitPrecompiledModules` were removed
(rebuilt automatically). No report xcresult of another request was touched.

## Not proved / open

- No physical device: memory and thermal behavior of the 1,800 px renders, the file
  picker, the share sheet and the Photos route are simulator or unit evidence only.
  Image work is off the main actor by construction (`Task.detached`), not measured.
- The `.taptionavatar` version-to-pixel binding is verified only for packs the library
  or the in-app importer created; a legacy folder-synced pack fingerprinted the user's
  original file bytes, so its file is accepted on SHA-256 integrity plus
  `sourceFingerprint == versionID` self-consistency.
- Not done: Photos album as a source for the new popup (the Style panel importer keeps
  it), per-tile scale/offset (adjustment is sheet-wide; replacement is per tile),
  semantic role selection, generation prompts and reference sheets, provider and
  license work, cross-device sharing beyond the file.
- The `.taptionavatar` picker is offered as `UTType(filenameExtension:)` plus `.data`;
  no `Info.plist` document type was declared, so Files does not associate the
  extension with FINALiER (an owner decision; it would be a plist change).
- Help copy was not updated for the new popup.
- `ReviewCommentStore` / `SpeakerVoiceProfileLibrary` `FINALiER` folder spelling was
  not changed (see above).


## Review after the first pass (2026-11-04)

- **Pack folder restored.** The first pass moved the pack root from `FINALiER` to `Finalier`. On a case-sensitive device that
  would have left every installed pack behind. The name stays `FINALiER`; `SubtitleStylePresetStore.resolvedURL` reuses
  `Finalier` only where the second spelling cannot exist, as on the simulator.
- The import seam `TAPTION_AVATAR_IMPORT_SHEET_PATH` is now DEBUG only.
- Deleting a pack synced from sheet images also deletes those images, because the next sync would recreate the pack. The
  confirmation now says so.

## Final evidence

- iPad 11 simulator, `final-ipad.xcresult`: 67 of 67. Normalizer, PackLibrary, ProjectAssetTransaction, LibraryStore,
  `FinalierProjectStoreTests`, `TaptionArchitectureBoundaryTests`, `AvatarPackManagerUITests`.
- iPhone 17 Pro simulator, `ui-iphone.xcresult`: `AvatarPackManagerUITests` 1 of 1.
- The earlier 92 of 92 run also held the Performance 23 and PolicyBoundary 3 suites, not rerun after the review changes.

## Still not proved

- **Existing packs on a physical device after this change.** The path logic keeps an exact `FINALiER` folder, but no device
  has run it. Check this before upload.
- Device memory and thermal behavior, real picker and share flows.
