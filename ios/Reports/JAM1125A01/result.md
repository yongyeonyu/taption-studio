# JAM1125A01 — jamo typing effect

Request: pickle-bridge `inbox/2026-11-25-1009-jamo-typewriter.md`. On
2026-11-26 the owner chose "JAM 자소 타자 효과부터 (권장)". This is an
exception to the W12 feature freeze and is not in candidate 373.

## Stage 1 (done): deterministic engine

New file:
`Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/JamoTypingEffect.swift`.
It is UI-free and does not change caption text.

- `JamoTypingKeySequence`: the two-set (두벌식) keys for each character.
  - Compound vowels (ㅘ ㅙ ㅚ ㅝ ㅞ ㅟ ㅢ) and compound finals (ㄳ ㄵ ㄶ ㄺ ㄻ ㄼ ㄽ ㄾ ㄿ ㅀ ㅄ)
    take two keys.
  - ㄲ ㄸ ㅃ ㅆ ㅉ take one shifted key.
  - Any other grapheme, emoji included, is one literal key.
- `HangulInputAutomaton`: a model of the input method.
  - A later key can move the final consonant into the next syllable
    (푷 + ㅕ → 표혀), or split a compound final (앉 + ㅏ → 안자).
  - ㄸ ㅃ ㅉ never become a final.
- `JamoTypingDecomposer.steps(for:)`: every visible state, ending with the
  exact original text. If a character's keys would join the previous syllable
  (가 + ㄱ → 각), it ends the composition first, the way a person would.
- `JamoTypingRhythm`: the built-in rhythm, which you can adjust.
  - 0.11 s per key.
  - +0.22 s after a space, +0.18 s after punctuation.
  - A repeated key takes ×0.55.
  - A speed multiplier.
  - Typing uses at most 80% of the cue, so the finished line holds on screen.
- `JamoTypingCuePlanner.cues(text:startFrame:endFrame:fps:rhythm:)`:
  contiguous half-open frame cues on the caption's own frame grid.
  - The cues cover the caption exactly, and the last cue is the full line.
  - A space adds no state of its own but keeps its pause.
  - When there are fewer frames than states, intermediate states are dropped
    evenly. The full line is never dropped.

## Evidence

- `swift test --filter JamoTypingEffectTests` in the package on macOS, under
  `build_lock.sh`, scratch path on the external volume.
- 2026-11-26: 17 of 17 passed (`swift-test-1.log`).
- What the tests cover:
  - The bridge example: ㅍ→표→푷→표혀→표현→표현ㅇ→표현으→표현을.
  - Compound vowels and finals (와, 의, 앉아, 안자, 닭이).
  - Shifted consonants (까, 있어, 아빠).
  - Standalone jamo (가ㄱ, ㅋㅋㅋ, ㅠㅠ).
  - Latin, digit and emoji graphemes.
  - Every line ends with its original text.
  - Each state changes only the last syllable.
  - Cue coverage and contiguity.
  - The space pause.
  - A 5-frame and a 1-frame caption.
  - The typing share, speed and repeated keys.

## Stage 2 (done in source): app integration

Owner approval 2026-11-26: "2단계 진행".

- **Value:** `Taption/Core/Common/TypingEffect/SubtitleTypingEffectSettings.swift`.
  - Holds the line ids with the effect and the speed (clamped to 0.5–3).
  - Keyed by the stable subtitle id. A text or timing edit keeps the
    effect; a deleted line drops it at save.
  - `SubtitleTypingEffectPresentation` gives the preview text at a frame and
    the export rows. The rows have the same speaker and source, and the last
    row keeps the line id.
- **Persistence:** a generation blob `subtitle-typing-effect.json`
  (`FinalierProjectPaths.subtitleTypingEffectRole`), written only when a line
  has the effect.
  - The first attempt used a `settings.json` key. `FinalierSettingsSeamTests`
    failed, because that key set is the format kit's contract with the sibling
    app. The storage moved to the app-owned blob, and the key set is unchanged.
  - The blob is read in `FinalierProjectStore.open` and set on open in
    `ContentViewModel+FCPXMLProjectApply.swift`. A project without it (or a
    plain FCPXML) has no effect and never inherits the previous project's.
- **Undo and dirty state:** `SubtitleEditHistory` gets before/after typing
  snapshots, the same pattern as the canvas settings.
  `ContentViewModel+SubtitleTypingEffect.swift` owns the toggle,
  `hasUnsavedSubtitleTypingEffectChanges`, the save-baseline reset and
  autosave scheduling.
- **Preview:** `ContentView` injects the `subtitleTypingEffect` environment.
  `VideoPlayerLocalizedSubtitleOverlay` shows the typing state for the
  displayed project frame, in both the editor and fullscreen.
- **Video export:** overlay, burned and smart-cut export receive cumulative
  rows (`ContentViewModel+ExportVideo.swift`), so the renderers are unchanged
  and show the same states as the preview.
- **SRT:**
  - Only the user's SRT export (`srtExportDocument`) is cumulative.
  - Saving the project's own SRT, autosave and backups keep one cue per
    caption. The caption is never rewritten.
- **Editor:**
  - The row's double-tap menu offers 타자 효과 넣기 / 타자 효과 빼기.
  - VoiceOver gets the same actions (`addTypingEffect` /
    `removeTypingEffect`), before delete.
  - The Korean and English copy is in `Language/screens/timeline.json`; the
    catalog was regenerated and `build_localization.py check` passes.
- **Docs:** `boundaries/export-video.md` "Jamo typing effect boundary", a
  CODEMAP row, and `test.md` W14 plus an iPad box.

## Evidence (stage 2)

All runs used a Debug build on a run-owned iPad Pro 13-inch (M4) simulator,
iOS 27.0, under `build_lock.sh`. The simulator was deleted afterwards. The load
average was about 90–100.

- **`run3.xcresult`, final:** 85 of 85 passed.
  - `SubtitleTypingEffectSettingsTests`: 8
  - `ContentViewModelTests` typing-effect tests: 4, which cover:
    - toggle and Undo/Redo
    - user SRT cumulative while the project SRT is unchanged
    - video rows equal to the preview states
    - project round trip, with no blob when empty
  - `applyingPresetChangesOnlyStyleAndUndoRestoresIt`: 1
  - `A11yDSubtitleEditorTests`: 19
  - `SubtitleEditHistoryTests`: 18
  - `FinalierProjectStoreTests`: 18
  - `FinalierSettingsSeamTests`: 5
  - `WordCorrectionRecognitionBaselinePersistenceTests`: 4
  - `SpeakerAvatarProjectAssetTransactionTests`: 3
  - `TaptionArchitectureBoundaryTests`: 5
- **`run2.xcresult`:** the 56 suites that pin the source text of a changed
  file. 920 of 922 passed.
  - `FinalierSettingsSeamTests/settingsCodingKeysMatchTheKitsContract()` failed.
    It is fixed by the blob move and passes in run3.
  - `BetaFolderAndAdminModeRemovalTests/burnedExportKeepsItsThreeDeviceFindings()`
    failed. It checks `HardwareVideoEncoder.swift`, which this change does not
    touch (last changed 2026-11-17). It is unrelated and was not fixed.
  - run2 came before the blob move; after the move only the seam and store
    suites were rerun.
- **Package:** `swift test` 17 of 17 (stage 1).
- The two generic-destination compile checks failed with
  `Unable to resolve module dependency: 'TaptionWaveformRuntime'` in
  `TaptionCoreEngine` (`build1.log`, `build2.log`). A run with the same tree
  against a concrete simulator builds and tests. This is a property of the
  generic destination, not of this change.

## Stage 3: speed control UI

Owner request 2026-11-26: "속도 조절 UI 진행해".

- **Menu:** on a line with the effect, the row's double-tap menu adds
  타자 속도 after 타자 효과 빼기. It opens a second menu, 타자 속도, with
  느리게 / 보통 / 빠르게 / 아주 빠르게 (0.75×, 1×, 1.5×, 2×).
  - The current preset shows a check mark and has the selected trait.
  - A custom speed from an older file matches no preset, so nothing is
    checked.
- **Scope:** one speed per project, shared by every line with the effect.
  This is the existing model value (`SubtitleTypingEffectSettings.speed`).
  The change goes through `setSubtitleTypingEffectSpeed`, so it is one Undo
  step and marks the project dirty.
- **VoiceOver:** the same 타자 속도 action, in the same position. The menu and
  the accessibility action share one entry point,
  `SubtitleEditorRowView.performRowContextAction`, which opens the speed menu.
  A chosen preset goes to the editor dispatcher, then to
  `onSetSubtitleTypingEffectSpeed`, which is guarded by the queue document
  lock.
- **Copy:** five rows in `Language/screens/timeline.json` (eng/kor). The
  catalog was regenerated and `build_localization.py check` passes.
- **Tests:**
  - `speedPresetsAreDistinctInRangeAndMatchBack()`
  - `typingSpeedTypesFasterIsOneUndoStepAndKeepsTheCaption()`
  - `A11yDSubtitleEditorTests`: the action order, names and route.
- **Evidence:** `run4.xcresult` on a run-owned iPad Pro 13-inch (M4)
  simulator, iOS 27.0, Debug, under `build_lock.sh`. The simulator was
  deleted afterwards.
  - 689 of 689 tests passed in 40 suites: the typing-effect tests, plus every
    suite that pins the source of a file this stage changed.
  - The first run failed one test,
    `contextActionsAreNamedActionsThatCallTheSameCallback()`, which pinned the
    old `perform:` text. Its pin now checks the new single entry point.
  - All three new or changed selectors appear as passed in the log.
  - Not checked on a device.

## Stage 4: owner UX (375)

- Cause: the double-tap menu was unreachable on the iPad (the text lane covers
  the row), and the owner wants the preview to stay normal.
- Solution: one settings menu (`SubtitleTypingEffectSettingsMenu.swift`) opened
  from the speaker popup, the double-tap menu and a timeline keyboard badge
  (`SubtitleTypingEffectTimelineBadge.swift`). Typed lines are green in the
  editor. The preview overlay is back to plain text. Split and merge inherit
  the effect (`inheriting(from:into:)` in the three registration paths).
- Evidence: run5 focused 106/106; run6 47 pinned suites 833/833 (simulator).
- Cut 00.03.69 (375); device proof in `device375/summary.md`.

## Remaining gates

- **Installed:** Debug 00.03.68 (374) from `965babcfc` on the iPad,
  2026-11-26; readback and launch only (`device374/summary.md`).
- **iPad physical check** (`test.md` box JAM1125A01):
  - preview sync during playback
  - Undo
  - save/reopen
  - cumulative SRT and burned video
- **Not built yet:**
  - A Help topic. It should say the speed is shared by all lines.
  - Typing state in the close-restore payload and the autosave recovery
    backup: an unsaved toggle is lost on crash recovery. A saved project keeps
    it.
- iPhone shares the code; its physical check comes later.
- Bridge: the reply is written and the file moved to `done/`.
- Committed as `8e9fcd9b4` and pushed to `main` (2026-11-26). The speed menu
  is `eaa1209e7`, also pushed.
