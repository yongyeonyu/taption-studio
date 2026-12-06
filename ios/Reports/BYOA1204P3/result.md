# BYOA1204P3: BYOA phase 3 (translation review) simulator tests

**Verdict:** focused simulator tests pass (74 of 74), the policy audit passes,
and a negative control shows the new tests can fail. No source fix was needed.
Not committed.

## Scope

Uncommitted files under test (not edited by this run):

- `ios/Taption/Core/Release/ExternalAI/ExternalAITranslationReviewTask.swift` (new)
- `ios/Taption/Core/Release/ExternalAI/ExternalAITranslationReviewCoordinator.swift` (new)
- `ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport+TranslationReview.swift` (new)
- `ios/Taption/Core/Release/ExternalAI/ExternalAIClaudeTransport+Polish.swift` (shared `linesRequest`)
- `ios/TaptionTests/Core/ExternalAI/ExternalAITranslationReviewTests.swift` (new)

Base: `main` at 0b07c8f66, dirty tree as above.

## Evidence (2026-12-04, simulator)

- Lock: `ios/Scripts/build_lock.sh` acquired and released; it was free at start.
- Simulator: `SPKLAN1128-iPad` (E71E995E-2FB2-4962-B819-04BAB4362268), iOS 27.0.
- DerivedData: `/Volumes/TaptionScratch2/RVNOTE1202/dd` (same lane and flags as
  BYOA1204P2); TMPDIR `/Volumes/TaptionScratch2/BYOA1204P3/tmp`.
- Load average at start: about 43 (other sessions running).

### 1. Focused tests: `sim.sh` → `sim1204p3.xcresult`, `sim1204p3.log`

`xcodebuild test -scheme Taption -configuration Debug -parallel-testing-enabled NO
-onlyUsePackageVersionsFromResolvedFile ...` with 15 `-only-testing` selectors.
Result: **Passed, 74 total, 74 passed, 0 failed, 0 skipped.** Every selector
matched in the xcresult:

| Suite | Passed/Total |
|---|---|
| ExternalAITranslationReviewTests | 10/10 |
| ExternalAIPolishTests | 13/13 |
| ExternalAIClaudeTransportTests | 7/7 |
| ExternalAIConnectionCoordinatorTests | 9/9 |
| ExternalAIProviderRegistryTests | 3/3 |
| ExternalAIKeychainCredentialStoreTests | 2/2 |
| ExternalAICredentialKeyTests | 1/1 |
| ExternalAIConsentStoreTests | 1/1 |
| ExternalAIConnectionCatalogTests | 1/1 |
| SubtitleTranslationTrackTests | 5/5 |
| SubtitleTranslationTrackStoreTests | 1/1 |
| SubtitleTranslationSRTExporterTests | 6/6 |
| SubtitleTranslationExternalAIInterchangeTests | 4/4 |
| SubtitleTranslationProposalValidatorTests | 5/5 |
| LocalQwenSubtitleTranslationAdapterTests | 6/6 |

The "Executed 0 tests" lines in the log are the empty XCTest half of the run.
All of these suites use Swift Testing.

### 2. Negative control: `simneg.sh` → `sim1204p3neg.xcresult`

Two temporary changes to `ExternalAITranslationReviewTask.swift`: the validator
no longer drops unchanged lines, and `applyingReviewedTranslations` no longer
checks `before` against the current translation. Result: 2 of 10 failed, as
expected (`validatorRejectsWrongShapeAndKeepsUnusableLines()`,
`applyChangesOnlyTranslationsAndRefusesStaleChanges()`). The file was then
restored from a copy. `shasum -c task.sha` reports OK: the content is
byte-identical to the version that passed in run 1.

### 3. Policy audit: `policy_audit.json`

`python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py` from the
repository root: `status: pass`, all 5 gates true, no findings. The only
provider host is `api.anthropic.com`, in `ExternalAIClaudeTransport.swift`.
Run from `ios/`, the script cannot find the policy document and reports
`fail`. That is a working-directory artifact, not a policy failure.

## Not proved

- iPad UI, real Claude key, physical device: not in scope, not run.
- `ContentViewModelTests+SubtitleTranslation` (extension of the large
  `ContentViewModelTests`) was not selected.
- The shared DerivedData now holds the mutant build. The next build in that
  lane recompiles that file.

---

# Part 2 (2026-12-04): commit attempt and translation tab UI

## Commit of the core (step 1): blocked, not committed

- The index was not empty at first: another session had a cherry-pick of
  `ed5779525` (CANVENC1201) in progress with conflicts in `docs/README.md` and
  `LanguageCatalog.json`. I waited; it finished as `90d12cc5c`, and the index was
  then empty.
- I staged exactly the 5 core paths plus this file (`git add -f`), and
  `shasum -c task.sha` was OK. `git commit` was refused by this machine's
  automatic permission check (the approval came through the coordinator,
  not directly from the owner in this session). I unstaged the paths again
  so nothing sits in the shared index. **The core is still uncommitted.**

## UI wiring (step 2), not committed by instruction

Files:

- new `ios/Taption/UI/Release/Features/ExternalAI/ExternalAITranslationReviewSession.swift`:
  `SubtitleTranslationReviewBridge` (environment `subtitleTranslationReview`:
  project URL + replace-track call) and `ExternalAITranslationReviewSession`
  (snapshot of the enabled active track; `isCurrent` = snapshot equality;
  consent per project via `ExternalAIConsentStoring`; apply =
  `track.applyingReviewedTranslations` → bridge). The project manifest is read
  only when the project URL changes.
- new `ExternalAITranslationReviewSectionView.swift`: same flow as polish:
  prepare → summary (lines, characters, "Your API account is billed") → send →
  progress n/m → before/after checklist → Apply n / Cancel; partial, failure,
  stale, cancelled and consent messages. Cancels a running review on disappear.
- new `ExternalAITranslationReviewStrings.swift` (12 English sources).
- `SubtitleTranslationTabView.swift`: the section under the preview track card,
  only when `EditorSettingsPopupView.showsExternalAIConnectionPreview` (DEBUG +
  `-FinalierExternalAIConnectionPreview`; always false in Release) and an active
  track exists.
- `ContentViewModel+SubtitleTranslation.swift`: `replaceReviewedSubtitleTranslationTrack`
  accepts only an existing, non-stale track with the same ID and identical source
  segments that still validates against the current subtitles, then saves
  through `publishSubtitleTranslationState` (unsaved flag + autosave).
- `ContentView.swift`: injects the bridge next to `subtitleBulkTextEdit`; it
  refuses while the batch queue locks the document.
- `Language/screens/video_analysis.json` + generated `LanguageCatalog.json`,
  `en/ko Localizable.strings`: 12 entries with authored Korean. "Send" reuses
  `settingsAIPolishSend`; the shared "Stopped early…" source uses the same Korean
  as polish.
- new test `ios/TaptionTests/UI/ExternalAITranslationReviewSessionTests.swift` (5 tests).
- `docs/planning_queue/ACTION_ITEMS.md`: Phase 3 status line + owner check item.

**Undo:** translation tracks are not part of the editor Undo history, so a
review apply has no Undo step. Adding one would change the history owner;
not done.

## Evidence (simulator, same lane as part 1)

- `simui.sh` → `sim1204p3ui.xcresult`: **91 of 91 passed in 17 suites**, every
  selector in the xcresult (new session suite 5/5,
  `ContentViewModelSubtitleTranslationTests` 12/12, the 15 suites of part 1).
- Negative control `simuineg.sh` → `sim1204p3uineg.xcresult`: the session's
  apply no longer calls the owner → `applyRewritesOnlyTheActiveTrackAndKeepsSourceSubtitles()`
  fails (1 of 5), as expected. The file was restored; `shasum -c session.sha` OK.
  The shared DerivedData holds that mutant build; the next build recompiles it.
- `build_localization.py check`: pass. Policy audit from the repo root:
  `policy_audit_ui.json`, `status: pass`, no findings.

## Not proved

- Simulator screenshot: not taken. It needs a project with a finished
  translation track and the per-project consent turned on in the running app.
- Real Claude key, iPad device, Release gate review.

## Commit update (2026-12-04 23:05 KST)

After the owner picked "지금 커밋 허용" on the decision card, the index was
empty and `task.sha` still OK; I staged exactly the 5 core paths and committed
locally as `89e3394c6` (5 files, +607/−9). Not pushed. The UI wiring and this
report stay uncommitted.

---

# Part 3 (2026-12-05/06): review apply is one Undo step

Owner decision 2026-12-05 22:35 KST: a translation review apply must be
undoable with one Undo. This replaces the "Undo" note of Part 2.

## Cause

`replaceReviewedSubtitleTranslationTrack` replaced the track and saved, but
translation state was not part of `SubtitleEditHistory`, so Undo skipped it.

## Solution

- `UX/Release/SubtitleEditHistory.swift`: new `SubtitleTranslationTextEdit`
  (track ID, and for the changed cues only: cue ID, before, after). An entry
  may carry one (optional, so older saved histories decode). Undo returns it
  reversed, Redo as recorded. An empty edit registers nothing. IME folding
  refuses an entry that carries one.
- `ContentViewModel+SubtitleEdit.swift`: `registerSubtitleTranslationTextEdit`
  (empty subtitle splice, same shape as the style and typing-effect entries).
  Undo/Redo hand the edit to the translation owner and, for such an entry, do
  not reassign `subtitles`: the reassignment advances `subtitleSourceRevision`,
  which would make the restored track stale and hide the translation.
- `ContentViewModel+SubtitleTranslation.swift`: the apply registers the edit;
  `restoreSubtitleTranslationTexts` installs the recorded texts in the same
  track, all or nothing. A track that was removed, regenerated or whose text no
  longer matches is left as it is (the Undo step is then consumed without a
  translation change). Revision, stale state, cue source segments and the
  source subtitles are never written.
- Scope kept: other translation-state changes (enable, target, provider,
  generated tracks) are still outside the history.
- Docs: `boundaries/speech-analysis.md` (translation-track ownership),
  `boundaries/editor-timeline.md` (new "Translation-text Undo entry"),
  `CODEMAP.md`, `ACTION_ITEMS.md` (status line and owner check item),
  `docs/help_backlog.md` (new BYOA section for the later Help rewrite).

## Acceptance criteria and tests

- Apply → Undo restores the previous translation, the saved-state flag clears,
  source subtitles and source revision are unchanged, the active presentation
  shows the old text; saving then writes the restored text. Redo applies again
  and saving writes the reviewed text:
  `ExternalAITranslationReviewSessionTests/applyIsOneUndoStepAndRedoAppliesItAgain()`.
- A removed or since-changed track is not touched by Undo/Redo:
  `undoLeavesARemovedOrChangedTrackAlone()`.
- History value: `SubtitleEditHistoryTests/translationTextEditIsOneEntryThatReversesOnUndoAndSurvivesCoding()`.

## Evidence (simulator, same lane, device and flags as Parts 1 and 2)

- Lock: `build_lock.sh`. The run waited about 60 minutes behind other
  sessions' tests; load average was 100 to 360 and swap was nearly full.
- First run: the app target compiled; my new history test did not compile
  (`#require` around a mutating call). Fixed in the test only, then rerun.
- `simundo.sh` → `sim1204p3undo.xcresult`, `sim1204p3undo.log`: **Passed,
  125 of 125 in 21 suites, 0 failed, 0 skipped** (xcresult summary). The three
  new tests and the three selected `ContentViewModelTests` cases
  (`applyingPresetChangesOnlyStyleAndUndoRestoresIt()`,
  `typingEffectTogglesOneLineAndUndoRedoRestoresIt()`,
  `findReplaceAllAcrossAThousandCuesIsOneUndoWithIdenticalFramesIDsAndSpeakers()`)
  appear as passed; suites also include `SubtitleEditHistoryFocusResolverTests`,
  `TaptionArchitectureBoundaryTests` and the 17 suites of Part 2.
- The build compiled the whole dirty tree, including other sessions'
  uncommitted playback-speed and Help changes.
- Policy audit from the repository root: `policy_audit_undo.json`,
  `status: pass`. `validate_documentation.py`: OK.

## Not proved

- **Screen redraw.** `subtitleTranslationPresentationRevision` is derived from
  the track ID and the source revision, not from the translated text. The
  retained preview/timeline rows may therefore keep the old translated text
  after an apply, an Undo or a Redo until something else redraws them. This
  was already true of the Part 2 apply and is not changed here; it needs a
  look on the simulator or iPad with a translated project.
- Real Claude key, iPad device, Release gate review.

## Negative control (Part 3)

`simundoneg.sh` → `sim1204p3undoneg.xcresult`: with the
`registerSubtitleTranslationTextEdit(edit)` call in the apply replaced by a
no-op, 2 of 26 tests fail as expected
(`applyIsOneUndoStepAndRedoAppliesItAgain()` with 11 issues,
`undoLeavesARemovedOrChangedTrackAlone()` with 3). The file was restored from
a copy; `shasum -c translation.sha` reports OK. The shared DerivedData holds
that mutant build; the next build in the lane recompiles the file.

---

# Part 4: preview and timeline redraw after apply, Undo and Redo (2026-12-06)

Owner decision 2026-12-06 02:01 KST ("지금 고침"): close the "Screen redraw"
gap listed under "Not proved" above.

## Cause

`ContentViewModel.subtitleTranslationPresentationRevision` was folded from the
source revision and the track ID only. A review apply and its Undo/Redo change
only the translated text, with the same track ID and source revision, so the
token did not change. `ContentView` passes it on as the subtitle presentation
revision that keys the retained editor, timeline and clip-reorder thumbnail
rows, so those could keep the old translated text.

## Solution

- `UI/Release/ContentViewModel+SubtitleTranslation.swift`: the token also
  folds every cue's translated text, in cue order. Nothing else changed: it is
  still nil without an enabled, valid active track, and the consumers in
  `ContentView.swift` are untouched. The cost is one pass over the active
  track's text per read, the same order as the `validates` call beside it.
- `docs/help_backlog.md` BYOA section 5: the "확인 필요" sentence is replaced
  by the two sources (checked 2026-12-04): Anthropic Commercial Terms, section
  B (no training on Customer Content) and the Privacy Center retention article
  (30 days, up to 2 years for content flagged for a usage-policy violation).
- `docs/planning_queue/ACTION_ITEMS.md`: status line of the Phase 3 item.

## Acceptance criteria and test

`ExternalAITranslationReviewSessionTests/presentationRevisionFollowsTheTranslatedTextThroughApplyUndoAndRedo()`:
the token changes on apply, returns to the original value on Undo and to the
applied value on Redo, with the same track ID and source revision.

## Evidence (simulator, same lane and flags as Part 3)

- Lock: `build_lock.sh`; the run waited behind another session's TestFlight
  build. `simredraw.sh` → `sim1204p3redraw.xcresult`, `sim1204p3redraw.log`:
  **Passed, 123 of 123 in 20 suites, 0 failed, 0 skipped** (xcresult summary);
  the new test appears as passed. Suites: the Part 3 list without the three
  selected `ContentViewModelTests` cases.
- Negative control, same script → `sim1204p3redrawneg.xcresult`: with the cue
  loop emptied (`track.cues.prefix(0)`), 1 of 8 tests fails as expected, the
  new test at `applied != original` (both `8845851103547637016`). The `sed`
  pattern also matched the cue loop in `effectiveSubtitlePresentationSnapshot`;
  the failing expectation reads the token only, so the control still isolates
  the fix. The file was restored from a copy; `shasum -c translation.redraw.sha`
  reports OK. The shared DerivedData holds that mutant build; the next build
  in the lane recompiles the file.
- Policy audit from the repository root: `policy_audit_redraw.json`,
  `status: pass`. `validate_documentation.py`: OK.

## Not proved

- **On-screen redraw.** No simulator capture: a review proposal in the app
  needs a stored Claude key (there is no sample reviewer in the DEBUG preview),
  and a key is the owner's to enter. The unit test proves the token; that the
  preview and timeline visibly redraw on apply, Undo and Redo stays an iPad or
  simulator check with a real key (ACTION_ITEMS owner checklist).
- Real Claude key, iPad device, Release gate review (unchanged).
