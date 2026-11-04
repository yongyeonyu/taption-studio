# STYPRS1104 — FEAT-014 Style Presets and Brand Kit (simulator proof)

Date 2026-11-04. Not committed; owner reviews and commits. No device touched.

## What already existed

- `Core/Common/Models/SubtitleStylePreset.swift`: `SubtitleStylePreset` and
  `SubtitleStylePresetLibrary` (add/remove/rename/updateSettings, cap 50,
  dedupe) with `SubtitleStylePresetTests`.
- `Core/Common/Utilities/SubtitleStylePresetStore.swift`: `style_presets.json`
  in Application Support as a bare JSON array, no schema version, corrupt file
  silently replaced on the next save; `SubtitleStylePresetStoreTests`.
- `UI/Release/SubtitleStylePanelView+Presets.swift`: an overlay with name field,
  Save, Apply, Delete (no confirmation), fixed 360/460 pt card.
- `SubtitleEditHistory` already carried optional before/after style snapshots.

## Cause (gap against the spec)

- Nothing set `isPresetOverlayPresented = true`: the overlay was unreachable.
- No version/generation, no newer-version tolerance, no portability (export or
  import), no rename or duplicate, delete without confirmation.
- Preset apply went through `onApply` → `applySubtitleStyleSettings`, which
  records no history entry, so it was not undoable.
- The fixed-width card would clip on iPhone.

## Solution

- `Core/Common/Models/SubtitleStylePresetKit.swift` (new): versioned document
  (`format`, `schemaVersion` 1, `generation`, `name`, `presets`), strict codec
  (1 MB bound, legacy array accepted, foreign format and newer schema rejected,
  values clamped via `normalized`, ids outside `[A-Za-z0-9._-]{1,64}` replaced,
  count capped), `merging` (same id updates, new appends) and `duplicating`.
- `SubtitleStylePresetStore`: `loadState()` (missing / readable / newer /
  unreadable), `save` bumps `generation`, refuses to overwrite a newer file,
  moves an unreadable file to a `style_presets.unreadable-*.json` sidecar.
  `resolvedURL` reuses an existing parent spelled in another case (see Finding).
- `UI/Release/Features/StylePresets/StylePresetLibraryCoordinator.swift` (new
  owner): overlay state, save/rename/duplicate/delete-with-confirmation, Brand
  Kit export file and import (bounded read, security scope), messages.
  `StylePresetStrings.swift`: copy; `Language/screens/subtitle_style.json`
  authored en + ko (four stale `literal_*` entries for the old file removed).
- `SubtitleStylePanelView+Presets.swift` rewritten: viewport-sized card
  (`maxWidth` 480 regular / full width compact, inset by the window safe area
  so the header clears the iPhone status bar), icon-only Import/Export in
  the header, name row doubles as rename, per-row `TaptionPopupMenu` (Rename,
  Duplicate, Delete) and an inline delete confirmation row.
  `SubtitleStylePanelView.swift`: My Defaults menu entry
  `button.subtitle_style.presets.open`, `@StateObject` coordinator,
  `.brandKit` import route, share-sheet export via the existing
  `DiagnosticsLogShareSheet`, optional `onApplyPreset` init parameter.
- Bridge: `ContentViewModel+StylePresets.swift` `applySubtitleStylePreset`
  calls the existing `applySubtitleStyleSettings` then
  `registerSubtitleStyleEdit(before:after:)` (added next to
  `registerVideoCanvasDisplaySettingsEdit` in `ContentViewModel+SubtitleEdit`).
  `EditorCanvasView` gains one defaulted closure
  `onApplySubtitleStylePreset`; `EditorCanvasView+Popups` and `ContentView`
  wire it with the same document-lock guards and `requestProjectSave()` as
  Save & Close.
- Docs: CODEMAP row, `boundaries/editor-ui.md` section, FEAT-014 entry in
  ACTION_ITEMS.

## Acceptance criteria and evidence

| Criterion | Proof |
|---|---|
| Persistence round trip, generation bump, legacy array | `unit-1.xcresult` `saveWritesVersionedDocumentAndBumpsGenerationPerSave()`, `legacyBareArrayFileLoadsAsGenerationZero()` |
| Unknown newer version left byte-identical, save refused | `newerSchemaVersionIsLeftIntactAndBlocksSaving()` |
| Unreadable file preserved as sidecar | `unreadableFileIsPreservedAsSidecarBeforeFirstWrite()` |
| Malformed / foreign / oversized import rejected; clamp, id and cap rules | `malformedAndForeignDocumentsAreRejected()`, `oversizedDocumentIsRejectedBeforeParsing()`, `importClampsValuesReplacesBadIdsAndCapsCount()` |
| Delete, rename, duplicate, import/export through the coordinator | `deleteRemovesOnlyThatPresetAcrossReload()`, `coordinatorSaveRenameDuplicateDeleteAndImportPersist()`, `mergeUpdatesSameIdAppendsNewAndDropsPastCap()`, `duplicateInsertsCopyAfterSource()` |
| Apply changes only style; text, timing, speaker, clips unchanged; undo restores | `ContentViewModelTests/applyingPresetChangesOnlyStyleAndUndoRestoresIt()` |
| Preview, project snapshot and export resolve the same value | `ContentViewModelTests/previewProjectSnapshotAndExportResolveTheAppliedPreset()` |
| Case-mismatched parent directory reused | `ui-ipad.xcresult` `resolvedURLReusesAnExistingParentSpelledInAnotherCase()` |
| Existing style and architecture tests | `unit-1.xcresult`: `SubtitleStylePresetTests` 10, `SubtitleStylePresetStoreTests` 3, `TaptionArchitectureBoundaryTests` 5, `savingSubtitleStyleDefaultDoesNotApplyOrDirtyCurrentProject()` |
| iPad: open project, change alignment, save, populated list, apply (`changed:true` in the automation log), reopen, delete with confirmation, screenshots | `ui-ipad.xcresult` `StylePresetsUITests` (see Runs) |
| iPhone: same flow | `ui-iphone.xcresult` (see Runs) |

### Runs

- `unit-1.xcresult`: 33 tests, 33 passed (iPad 11 sim). Every selector listed
  above appears in the xcresult.
- `ui-ipad.xcresult` (iPad 11, `52BE3304`): 14 tests, 14 passed = `SubtitleStylePresetKitTests` 13 (incl. `resolvedURLReusesAnExistingParentSpelledInAnotherCase()`) + `StylePresetsUITests/testSaveApplyAndDeleteAStylePresetOnAnOpenProject` 1. Automation log `ui-automation-pad.jsonl` carries `subtitle_style_preset_applied` with `changed:true`; the project was saved after apply (`Project saved: finalier_sample_intro_4.finalier` on screen).
- `ui-iphone.xcresult` (iPhone 17 Pro, `587D7D88`): 1 test, 1 passed; card spans the width below the status bar and above the tab bar (`style-presets-frames.txt`: apply row at y=202). Earlier failing iterations (Save not hittable behind the keyboard, EEXIST on `FINALiER`, confirm tap during menu dismissal, card under the status bar) were fixed and rerun; superseded xcresults deleted.

Screenshots are attachments in the UI xcresults (`style-presets-opened`,
`-populated`, `-applied`, `-delete-confirm`); copies for review:
`ui-ipad-att/`, `ui-iphone-att/`.

## Finding (pre-existing, not fixed here)

In the simulator, `Application Support/Finalier` (created by
`FinalierProjectPaths`) blocks the style stores' `FINALiER` spelling: the
sandbox lookup does not find `FINALiER` yet `mkdir` returns EEXIST, so
`SubtitleStyleUserSettingsStore.save` ("Save as My Default", recent style)
fails there with CocoaError 516. The preset store now resolves the existing
spelling; the user-settings store is outside this request's allowlist and was
left unchanged. On a case-sensitive device both spellings are separate
directories and work.

## Not done / not proved

- Cosmetic: on iPhone portrait the popup chrome is translucent, so the
  phone top-rail glyphs show faintly through the first preset row.

- Share-sheet export and Files-picker import were exercised only through the
  coordinator (unit) and the icon-only header buttons exist on screen; the
  system share sheet and document picker were not driven in the UI test.
- No in-app Brand Kit name editor; the kit name is the file name
  (`FINALiER Brand Kit.json`) and the stored `name`.
- Word Motion defaults are out of scope (FEAT-008 does not exist).
- No physical device, TestFlight or Release-stack measurement. The one added
  `EditorCanvasView` stored property is a 16-byte closure.
- Burn-in parity is proved through the shared `subtitleStyleSettings` read
  (SRT with speaker colours compared byte-for-byte); no video was rendered.


## Review after the first pass (2026-11-04)

- The name field's placeholder was nearly invisible on the dark card; it now has a readable prompt color.
- The automation event no longer logs the user's preset name; it keeps the id.
- The system sheets were not driven before. `StylePresetsUITests` now opens the export share sheet ("FINALiER Brand Kit",
  JSON, 12 KB on screen) and the import document picker, and closes each.
- `isHittable` reads false for visibly tappable overlay controls in this test, so it is not used as proof of closing.

## Final evidence

- iPad 11 simulator, `final-ipad.xcresult`: 34 of 34, including `StylePresetsUITests`,
  `applyingPresetChangesOnlyStyleAndUndoRestoresIt()` and `previewProjectSnapshotAndExportResolveTheAppliedPreset()`.
- iPhone 17 Pro simulator, `ui-iphone.xcresult`: `StylePresetsUITests` 1 of 1.

## Still not proved

- Importing a real kit through the picker on screen: the picker opens and cancels; decoding is covered by unit tests.
- A rendered burn-in or FCPXML output: parity rests on one shared `subtitleStyleSettings` value.
- Physical device and the Release stack gate. `EditorCanvasView` gained one optional closure, so the gate must run
  before the next upload.
- Simulator-only: `Application Support/Finalier` blocks the `FINALiER` spelling, so Save as My Default fails there
  (CocoaError 516). The preset store works around it. Device behavior of `SubtitleStyleUserSettingsStore` not checked.
