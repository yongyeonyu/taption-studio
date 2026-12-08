# ARTSRT1208: SRT text-art warning on the bundle, translation and batch exports

Project-thread brief 2026-12-08, following the choice reported in
`ART1125A01`: show the "text art can lose its shape in SRT" warning, already
shown by the main SRT save, in the completion notice of the bundle,
translation and batch exports, only when text art exists; with tests.

## Cause

Only `completeSRTSaveSuccess` (main SRT save) chose its notice by
`FeaturePhoneArtPolicy.isArt`. Three other exports also write SRT files:

| Export | Completion notice before |
|---|---|
| Final Cut Pro bundle (zip with `captions.srt`) | "Final Cut Pro files exported: name" |
| Translation SRT export | none on success |
| Queue SRT output (`CollectionQueueOutputCoordinator`) | "Completed" |

## Solution

`Core/Engine/Policy/TextArtSRTExportNotice.swift` chooses each notice; no
state is stored.

- Bundle: `handleFCPXMLExportPickerCompletion` shows "Final Cut Pro files
  exported: {name}. Text art can lose its shape in SRT. Burned-in video keeps
  it." when the saved export is the zip and the project's captions hold art. A
  transition-substitution notice keeps its own wording.
- Translation: on a successful save `noteSubtitleTranslationSRTExportSaved()`
  shows the warning sentence alone when the source captions hold art; without
  art there is still no notice.
- Queue: after an SRT output run with art in any written file the queue
  message is "Completed. Text art can lose its shape in SRT. Burned-in video
  keeps it."; WebVTT output and the "videos skipped" notice are unchanged.
- Copy: three catalog entries in `Language/screens/import_export.json`, each
  ending with the sentence the main SRT save already uses, English and
  authored Korean ("텍스트 아트는 SRT에서 모양이 달라질 수 있습니다. 영상에 입힌
  자막은 모양을 유지합니다.").

Files: `TextArtSRTExportNotice.swift` (new), `AppUIStrings.swift`,
`BatchCaptionQueueStrings.swift`, `ContentViewModel+ExportThirdParty.swift`,
`ContentViewModel+SubtitleTranslation.swift`, `ContentView.swift` (one
`switch` in the translation picker completion),
`CollectionQueueOutputCoordinator.swift`, the catalog and generated strings.

## Not covered

- The FCPXML + SRT export without the bundle uses the same completion handler
  but was not in the brief; its notice is unchanged (pinned by
  `aPlainFCPXMLExportIsNotTheBundleNotice()`).
- A batch auto-caption run writes an SRT per video and has no completion
  notice to attach to.
- The imported-monospaced-font question: untouched, as instructed.

## Evidence

Simulator `claude-ipad` (iPad, iOS 27.0), Debug, worktree at `4919f06b0` plus
this change. No physical device.

| Run | Executed | Passed | Failed | Skipped |
|---|---|---|---|---|
| `unit-02.xcresult`: `TextArtSRTExportNoticeTests` 11, `CollectionQueueOutputCoordinatorTests`, `FeaturePhoneArtCueTests`, `AppUIStringsTests`, `AppUILocalizationTests`, `ContentViewModelTests/staleThirdPartyPickerCallbacksCannotClearNewerPreparedExports()` | 76 | 76 | 0 | 0 |
| `nofix-01.xcresult`: art detection in `TextArtSRTExportNotice` disabled | 76 | 72 | 4 | 0 |

- `unit-01` did not compile (test file lacked two module imports); 0 tests ran.
- `nofix-01` failures: the bundle, translation and queue warning tests and the
  detection test.
- The bundle and translation tests drive `ContentViewModel`; the queue tests
  run `CollectionQueueOutputCoordinator` to written files. The share sheet and
  document picker themselves are not exercised.
- `build_localization.py check`, `validate_documentation.py`,
  `git diff --check`: pass.

## Remaining gates

- iPad (in `ACTION_ITEMS.md`, "ARTSRT1208 SRT warning on other exports"): the
  three notices on a real export with and without a text-art caption.
- Help: `docs/help_backlog.md` "문자 그림"; app Help not edited.
