# REVPKG1104 — FEAT-017 offline review package

Date: 2026-11-04. Branch `main`, not committed. Simulator proof only (no device touched).

## Cause

FEAT-017 had no implementation: a reviewer without FINALiER could not see the
cue list and findings, and there was no way to bring comments back against
stable caption identities without risking an overwrite of newer edits.

## Solution

- Core owner `ios/Taption/Core/Common/Review/`:
  - `ReviewPackageBuilder.swift`: `ReviewPackageIdentity` (frame range equal to the
    persisted `subtitles.json` mapping, `SHA-256(projectID|segmentID|text)`,
    frame-derived SRT timecode), cue/finding model, self-contained HTML (strict
    CSP `default-src 'none'` with SHA-256 hashes of its own script and style, no
    remote URL, data embedded as `<`/`>`/`&`/U+2028/U+2029-escaped JSON, DOM built
    through `textContent`), writer (`<stem>-review.html`, or `<stem>-review.zip`
    with `index.html` + `media/` zipped through `NSFileCoordinator .forUploading`).
  - `ReviewCommentCodec.swift`: comments file format, bounded strict decode
    (2 MB, 2 000 records, per-record validation, duplicates rejected, wrong
    project refused whole), `ReviewCommentReconciler` (current / changed /
    vanished / general).
  - `ReviewCommentStore.swift`: `Application Support/FINALiER/ReviewComments/<projectID>.json`,
    versioned, atomic, unreadable file moved to a sidecar, newer schema blocks saving.
- Feature owner `ios/Taption/UI/Release/Features/ReviewPackage/` (state, coordinator,
  strings, view). Captions and media are opt-in and off by default; the popup states
  the contents before export. Export saves first (existing save action), builds from
  `correctedSubtitlesForCurrentFPS()` + `subtitleLintFindings` off the main actor,
  shares through `DiagnosticsLogShareSheet`, removes the temp folder when the sheet
  closes. Import through the Files picker (`.json`). Reimport never edits subtitles.
- App bridge `ContentViewModel+ReviewPackage.swift` (snapshot, save hook, media list
  from the saved package head, log, Help practice refusal). Menu rows in
  `ProjectMenuPopupView` and `PhoneMoreMenuPopupView`; overlay mounted in `ContentView`
  through `.taptionPresentReviewPackage`.
- Copy: `Language/screens/review_pkg.json` (en + ko authored), resources regenerated.
- Docs: `CODEMAP.md` row, `boundaries/project-storage.md` section, FEAT-017 entry.

Decisions: media = originals referenced by non-deleted timeline clips, copied and
zipped (no proxy rendering; stated as open). Export reads the in-memory state after
saving, so package == saved document and no unsaved edit is lost.

## Reused

`SubtitleSegment.id` (persisted as record `id`, restored by the fast open path),
`FinalierProjectPaths.projectID` / `FinalierPackage.readManifest`,
`FinalierTimelineRecordBuilder` frame mapping via `SubtitleTimeEditing.signedFrame`,
`SubtitleSegmentIndexing.exportCueIndexByID` + `SRTFormatter` (same cue numbers and
timestamps as the QC report), `SubtitleWarningDetailFactory` for finding titles,
`subtitleLintFindings`, `FinalierProjectStore.open` + `FinalierMediaInventory` for the
media list, `saveCurrentProjectAsFCPXMLForSaveAction`, `DiagnosticsLogShareSheet`,
`SubtitleStylePresetStore.resolvedURL`, `TaptionBoundedFileReader`,
`FinalierMediaManager*` as the structural template. `SubtitleDamageScanPolicy` was
read but not reused: it is a repair-offer scan, not a reviewer finding source.

## Acceptance criteria and evidence

Unit (iPad 11 `unit-ipad.xcresult`: 32/32 passed, 7 suites incl.
`TaptionArchitectureBoundaryTests` 5/5; iPhone 17 Pro `iphone.xcresult`:
28/28 = the same 27 review tests + the UI test before the final card-height change;
the UI proof that counts is `ui-iphone.xcresult`). Every selector below appears in
the xcresult.

| Criterion | Test |
|---|---|
| Captions/media excluded unless selected (bytes; known subtitle, speaker, finding word absent) | `ReviewPackageBuilderTests/packageWithoutCaptionsCarriesNoCaptionTextSpeakerOrDetail()`, `htmlOnlyPackageNeverTouchesMediaAndIsRemovable()` |
| Hostile subtitle escaped (`</script>`, `<img onerror>`, U+2028) | `packageWithCaptionsCarriesEscapedTextAndDetails()`, `ReviewPackageHTMLRenderTests/pageRendersCuesEscapesHostileTextAndSavesImportableJSON()` |
| CSP present, hash equals the emitted script/style, no remote URL | `pageHasStrictCSPMatchingItsOwnScriptAndNoRemoteURL()` |
| 29.97 timecodes from frames (frame 30 → `00:00:01,001`; frames equal `subtitles.json` records) | `timecodesComeFromFramesAt2997()` |
| Comment round trip (browser JSON → codec → reconcile → current) | `pageRendersCues…()`, `ReviewCommentCodecTests/roundTripAcceptsAnchoredAndGeneralComments()` |
| Wrong project refused | `wrongProjectIsRefusedWhole()`, `ReviewPackageCoordinatorTests/importStoresMatchingFileAndRefusesAnotherProject()` |
| Malformed / oversized / foreign / newer refused; bad records rejected and counted | `malformedForeignNewerAndOversizedAreRefused()`, `badRecordsAreRejectedAndCountedNotRepaired()` (11 rejected, 1 kept) |
| Changed and vanished segments as conflicts (text or timing) | `reconciliationReportsCurrentChangedVanishedAndGeneral()` |
| Reimport leaves subtitles byte-identical | `reimportLeavesTheSubtitlesByteIdentical()` |
| Segment identity survives save and reopen (store publish→open, and model open→save→reopen) | `ReviewPackageIdentityTests/segmentIDsSurvivePublishAndOpenAtTheStoreLevel()`, `segmentIDsSurviveTheModelsOpenSaveAndReopen()` |
| Store: generations, sidecar for unreadable, newer schema blocks, FINALiER root | `ReviewCommentStoreTests` (5) |
| Export saves once, builds the announced file, cleanup removes it; refused save exports nothing | `ReviewPackageCoordinatorTests` (3) |
| Media zip (two files with colliding names, zip signature, staging removed; missing media fails whole) | `mediaPackageIsAZipWithIndexAndCopiedFiles()`, `missingMediaFailsTheWholeExport()` |
| Page opens headless with script running under its CSP; Save produces importable JSON (ko copy) | `ReviewPackageHTMLRenderTests` (2, WKWebView) |

UI (`ReviewPackageUITests/testReviewPackageExportsFromAnOpenProjectThroughTheShareSheet`,
start-ch2 real project, `ui-ipad.xcresult` and `ui-iphone.xcresult`, 1/1 each, run after the last view edit):
opens from the Project menu (iPad) / phone More menu, statement reads "stay out"
by default and "are included" after the toggle, export → real share sheet
(`ActivityListView`/`UIActivityContentView`) closed by `header.closeButton`, automation
event `review_package_exported` with `includes_captions:true`, status
`Package ready: finalier_sample_intro_7-review.html`, popup narrower than the
window; screenshots `review-package-open/captions-on/share-sheet/exported` in
each xcresult (inspected: card fits on both, text contrast fine).

## Not proved / open

- No physical device run; simulator only.
- Media zip proved with synthetic files, not with the start-ch2 media through the
  popup (the UI test exports HTML only). A large source copy has no space
  preflight or progress.
- No proxy rendering: media export hands over the originals the owner selected.
- Import through the real Files picker is not driven by a UI test (the picker is a
  system surface); the import path is proved at the coordinator level with files on disk.
- Legacy FCPXML projects without a valid sidecar re-key subtitle rows on open
  (`FCPXMLProjectOpen` slow path), so their comments appear as conflicts.
- Comments cannot seek the playhead or be resolved/replied; the user acts in the editor.
- HTML copy exists in en and ko; other languages fall back to English.

Note: start-ch2 opens a project from outside the library, so each export's
save-first step lands in a new numbered library copy
(`finalier_sample_intro_7`, `_11`); the popup follows the new URL as designed.
Automation logs: `ui-automation-pad.jsonl`, `ui-automation-phone.jsonl`.


## Review after the first pass (2026-11-04)

- Added a free-space check: media can take three times its size while packaging. Too little space refuses before any copy.
- The contents statement now names the project name and the caption fingerprint, which are in the package even with
  captions off.

## Final evidence

- iPad 11 simulator, `final-ipad.xcresult`: 34 of 34, including `tooLittleFreeSpaceRefusesBeforeCopyingAnyMedia()`,
  `ReviewPackageHTMLRenderTests` and `ReviewPackageUITests`.
- iPhone 17 Pro simulator, `ui-iphone.xcresult`: `ReviewPackageUITests` 1 of 1, run before the free-space check. Screenshot
  of the popup seen. The statement wording changed after these runs: copy only.

## Still not proved, beyond the list above

- A caption fingerprint in a captions-off package lets someone holding the package test a guess of a short caption.
- A real large media export, and whether Foundation's archiver handles files over 4 GB. There is no cancel in the UI.
