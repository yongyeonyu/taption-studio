# REVFIX1128: fixes from the four-angle review

Source of findings: `ios/Reports/REVIEW1128/result.md` (24 findings, read-only
review of `0f47160e5`). This file tracks which ones are fixed.

## Fixed in source (uncommitted)

### Finding 8: typing-effect SRT cues overlapped

- Cause: `SRTFormatter` pads every cue to at least 0.1 s. Typing-effect rows
  are 1 to 3 frames long, so each padded row ran into the next one.
- Solution: `SRTFormatter.format` passes the next exported cue's start to
  `formatCue`. `normalizedEndTime(_:start:nextCueStart:)` caps the padded end
  there. A cue's own end is never shortened, and a next cue that does not
  start later changes nothing.
- Files: `ios/Taption/Core/Common/SRT/SRTFormatter.swift`.

### Finding 15: row marker flag kept its old colour

- Cause: the UIKit transcript key carried marker frames only. Saving a memo
  or chapter title changes the marker's content kind, not its frame.
- Solution: `SubtitleEditorScrubTranscriptVisualStateKey` carries
  `timelineMarkerContentKinds`, and the row reuse scope compares it.
- Files: `ios/Taption/Core/Engine/Policy/SubtitleEditorScrollFollowPolicy.swift`,
  `ios/Taption/UI/Release/SubtitleEditorScrubTranscriptSurface.swift`,
  `ios/Taption/UI/Release/SubtitleEditorPanelView.swift`.

### Finding 1: background did not save during subtitle editing

- Cause: `runInstantDurableAutosave` returned while a subtitle editing
  session was active, for every reason. The owner (2026-07-25) made
  app-background the automatic save point, so edits typed in editing mode
  had no save at all if iOS ended the app.
- Solution: `SubtitleAutosaveDebouncePolicy.allowsDurableAutosave` lets the
  `background` reason through. Other reasons still wait for the session end.

### Finding 5: a coalesced save request was dropped

- Cause: a request made while a save is in flight is coalesced. The re-run
  went through the mid-editing debounce, which is off by default and returns
  at once. The finished save also deleted the recovery copy of the newer edit.
- Solution: the coalesced request's reason is kept
  (`instantAutosavePendingRerunReason`) and `rerunCoalescedDurableAutosave`
  runs the save again when the debounce is off. After a publish, a session
  that is still dirty rewrites its recovery copy on the new head instead of
  removing it.
- Limit: the re-run does not hold a background-task assertion of its own.

### Finding 2: the recovery copy never restored subtitle rows

- Cause: the copy's environment held clips, cuts and markers. The rows were
  written only as SRT text that nothing read back.
- Solution: `SubtitleAutosaveBackupEnvironment.subtitles` (optional, absent
  in older copies) stores the rows. The restore puts them back after the
  clips, only over a package head that passed the identity gate
  (`SubtitleAutosaveRestorePolicy`). A rows-only difference now also
  triggers the restore.
- Limit: not checked on a project that uses the source-subtitle structure,
  and not on a device.

### Finding 3: Media Manager and review package rebuilt the live working set

- Cause: `FinalierProjectStore.open` always rebuilds the working set from
  the head and removes the old directory, which may hold unpublished files.
- Solution: `open(url:materializesWorkingSet:)`. The Media Manager refresh
  and the review-package media listing pass `false`.

### Finding 7: an audio-enhancement result alone was not saved

- Cause: `hasAutosaveEligibleEditChanges` had no term for it.
- Solution: `hasUnpublishedAudioEnhancementAsset`, set when a run's result
  is adopted, part of the eligibility check, cleared by both baseline
  resets.
- Limit: a change of the playback selection alone does not set it. An
  install that lands exactly while a save publishes can be cleared with it.

Files for 1, 2, 3, 5, 7: `ContentViewModel.swift`,
`ContentViewModel+Autosave.swift`, `ContentViewModel+FCPXMLSave.swift`,
`ContentViewModel+SubtitleEdit.swift`, `ContentViewModel+AudioEnhancement.swift`,
`ContentViewModel+RecentProjectOpen.swift`, `ContentViewModel+ReviewPackage.swift`,
`FinalierMediaManagerCoordinator.swift`, `FinalierProjectStore.swift`,
`SubtitleAutosaveBackupStore.swift`.

## Second batch (uncommitted)

### Finding 13: a Consolidate killed mid-copy could never be retried

- Cause: the run left `Media/<id>/<file>` while the head still said
  external. `addManagedMedia` then threw `managedMediaDestinationExists` on
  every later run.
- Solution: before copying a record the head marks external,
  `FinalierProjectStore.consolidateMedia` removes a leftover
  `Media/<mediaID>/` folder. Only a killed run can have made it.
- File: `ios/Taption/Core/Common/Project/FinalierProjectStore+Media.swift`.

### Finding 9: FCPXML reopen misplaced gap captions and skipped `<caption>`

- Cause: a `<gap>` reset the owning clip and dropped its position, so a
  caption between clips landed at its gap-local offset from 0. Only `title`
  elements were read, and the editable-caption export writes `<caption>`.
- Solution: the parser keeps the gap's timeline start (`offset` minus
  `start`) on captions inside it, the reconstruction adds it, and `caption`
  is read like `title`.
- Files: `FinalCutProjectImport.swift`, `FinalCutProjectImport+AppModel.swift`.
- Limit: only the slow open path uses this parser; the fast path installs the
  sidecar subtitles.

### Finding 12: not fixed

- The fix is one `guard !Task.isCancelled` after the cache lookup, but the
  detection task has no seam a test can hold, so it cannot land with a
  behavior test that fails without it. It needs a lookup seam first.

### Second batch evidence

- `FinalierMediaRelinkTests/consolidateRecoversFromALeftoverCopyOfAKilledRun()`
  and `FinalCutProjectImportAppModelTests/aCaptionInAGapBetweenClipsKeepsItsTimelinePosition()`
  (title and caption export, round trip).
- run5 (FCPXML import/export, Finalier media and store suites,
  `ContentViewModelTests`): 1212 tests in 33 suites. Both new tests passed.
  The same two Whisper cache tests failed as on the base.

### Finding 12: stale video opened after the conversion-cache lookup

- Cause: the detection task awaited the cache lookup and went on without a
  cancel check, so a task cancelled meanwhile (another video picked, editor
  left) still opened the old video or raised its conversion prompt.
- Solution: `guard !Task.isCancelled` after the lookup.
- Test seam (DEBUG only): `MediaCompatibilityOpenTestSeams` overrides the
  XCTest bypass of the AV1 prompt gate and runs a hook after the lookup.
  `shouldBypassAV1PromptForDirectOpen()` reads it on the direct-file path.
- Test: `aCancelledCompatibilityOpenRaisesNoPromptAfterTheCacheLookup()`
  opens a minimal Matroska file with a VP9 CodecID; the control open raises
  the prompt, the open cancelled after the lookup does not.

### Owner 2026-11-28: the typewriter icon stays on the segment

- The owner saw the icon follow the playhead. It now sits at the segment's
  own top-left corner; `leadingOffset` is removed from the block view and
  the badge layer (`SubtitleTypingEffectTimelineBadgeMetrics.badgeCenter`).
- Test: `theIconStaysAtTheSegmentTopLeftCorner()` replaces
  `theIconFollowsTheVisibleLeftEdgeOfALongSegment()`.

### Third batch evidence

- run7 (TYPEFX1128 suite list, the VAD test and the fix-12 test): exit 0,
  793 tests in 45 suites passed.
- run6 (interrupted, `ContentViewModelTests` and `MediaIngestCodecPolicyTests`):
  the fix-12 test passed. `manualVADStartsWaveformSpeechRegionsWithoutWaitingForWaveform()`
  failed once under load and passed in run2, run4, run5 and run7.
- Installed: Debug 00.03.72 (378) built from this tree and installed over the
  app on the iPad; readback 378, launch OK (`device/`).

## Fourth batch: findings 19, 20, 4 (2026-11-28, uncommitted)

- 19, background save assertion. Cause: the assertion began inside the new
  Task, had no expiration handler, and ended at once when the background
  request coalesced behind a save already in flight. Fix:
  `BackgroundAutosaveAssertion` (new, `UI/Release/BackgroundAutosaveAssertion.swift`)
  begins synchronously in `prepareForBackgroundEnergySaving`, ends once on
  expiry or when the save chain is idle; `InstantAutosaveIdleSignal` is
  signalled at the end of `runInstantDurableAutosave` when nothing is in
  flight. Test: `theBackgroundAssertionCoversTheInFlightSaveAndEndsOnce()`.
- 20, `copyPackage`. Cause: the package appeared at the destination before
  `Media` was moved in. Fix: build at a hidden `.<name>.copying-<uuid>`
  sibling, move `Media` in, then one rename to the destination. Test:
  `FinalierMediaRelinkTests.aCopiedPackageAppearsOnlyWithItsManagedMediaInside()`
  (records whether every arrival at the destination already holds `Media`).
- 4, speech audio from a transition composition. Cause: recognition and
  diarization read `tracks.first`; with a transition, every other clip's
  audio is on the second lane track. Fix: for an `AVComposition` with more
  than one audio track, read `AVAssetReaderAudioMixOutput` of all tracks
  (`WhisperRecognitionAudioExtractor.swift`, `SpeakerDiarizationAudioExtractor.swift`).
  A plain file keeps its first track. Test: `MultiTrackSpeechAudioTests`
  (two-lane tone composition; clip B's range must not be silent).
  `AudioWaveformExtractor` has the same `.first` pattern and was not changed.
- run8: 418 tests in 32 suites passed (19, 20 and the pinned-source suites).
- run9: 463 tests in 28 suites passed (`MultiTrackSpeechAudioTests`,
  `WhisperRecognitionSkeletonTests`, `SpeakerDiarizationTests` and the base list).
- run10neg: with the fix for 4 switched off, both `MultiTrackSpeechAudioTests`
  tests failed (clip B silent, audio cut at 1 s); the fix was restored after.
- Not run: the full suite; nothing on a device. 19 and 20 were not run with
  the fix removed: the old code never called the assertion seam, and created
  the package at the destination before `Media`, so both tests fail on it.

## Fifth batch: findings 14, 21, 6 (2026-11-28, uncommitted)

- 14, blob GC. Cause: `maintain()` kept only blobs of valid kept
  generations, so a sibling generation still arriving over iCloud (no
  `generation.json` yet) and a quarantined one lost their blobs after the
  grace period. Fix (`FinalierPackage+Publish.swift`): no blob GC while any
  candidate is `.unavailable`; blobs named by decodable ledgers in
  `Quarantine/` stay referenced. Test:
  `blobGCKeepsBlobsOfArrivingAndQuarantinedGenerations()` (package tests),
  failed before the fix (`pkg/neg14.log`).
- 21, false conflict head. Cause: only valid generations named parents, so
  with 5←6←7 and 6 invalid, 5 was a leaf and reported as a sibling head. Fix
  (`FinalierPackage.swift` `recover`): parents are followed from valid
  generations through decodable ledgers of invalid or quarantined ones. A
  newer invalid generation never hides the head it was built on. Tests:
  `anInvalidMiddleGenerationDoesNotMakeItsParentAConflictHead()` (failed
  before, `pkg/neg21.log`) and `aNewerInvalidGenerationStillOpensItsParentAsTheHead()`.
  A first version counted every invalid ledger's parent and crashed (empty
  leaves); fixed before recording.
- 6, save across an editor exit. Cause: the save re-checked only the
  deletion generation after its awaits. Fix: `editorSessionGeneration`
  (bumped in `exitEditorSession` and `applyOpenedFCPXMLProject`) is captured
  at entry and checked beside every deletion guard and before the
  post-publish state update. DEBUG seam `FCPXMLSaveTestSeams.videoDidResolve`.
  Test: `aSaveSuspendedAcrossEditorExitDoesNotPublishTheEmptiedSession()`.
  Not run with the fix removed; without it nothing stops the resumed save.
- Package tests (`swift test`, macOS, scratch on the external volume): 86
  passed (`pkg/pos21.log`).
- `ios/Packages/FinalierProjectFormatKit` is a symlink to the separate
  repository `/Users/u_mo_c/Documents/finalier-kit` (shared with BOKKI
  Editor). The 14 and 21 fixes are commit `67ea2a4` there (owner: "finalier-kit에
  따로 커밋"); BOKKI Editor was not built or tested against it.
- run11 (`ContentViewModelTests`, Finalier store suites, pinned-source
  suites): 1299 tests in 37 suites; the only failures are the two base
  failures `whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask()`
  and `mediumDownloadButtonUsesCompleteLocalCacheBeforeRuntimeGate()`.
- Not fixed: 11 (a cancelled deferred VAD start). With `resetState: false`
  the load state stays `.loading`, and the late start may be what finishes
  it today; returning early could leave the spinner stuck. Needs a runtime
  check of every `resetState: false` caller first.

## Evidence

- Tests: `ios/TaptionTests/UX/ReviewFixes1128Tests.swift` (3 new tests). Each
  calls the new parameter or member, so it does not compile without the fix.
- run1 (`run.sh run1`, simulator SPKLAN1128-iPad, Debug, build lock held):
  exit 0. Swift Testing 364 tests in 25 suites passed, XCTest 3 passed. The
  three new tests appear as passed in `run1.log`. The run covers every suite
  that names the edited files.
- Tests for 1, 2, 3, 5, 7: `ContentViewModelTests+ReviewFixes1128.swift`
  (4 new), two new tests in `ContentViewModelTests+FCPXMLOpen.swift`, one in
  `FinalierProjectStoreTests.swift`.
- run4 (`ContentViewModelTests`, the four Finalier store suites,
  `SerialAutosaveCoalescingStateTests`, plus the run1 list): 1192 tests in 31
  suites. All seven new tests passed. Two tests failed:
  `whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask()` and
  `mediumDownloadButtonUsesCompleteLocalCacheBeforeRuntimeGate()`. Both
  already fail on the base (`ios/Reports/SOLGAP1127/run5base.log`).
- run3 (20 suites that pin the edited files): 649 tests, one failure,
  `burnedExportKeepsItsThreeDeviceFindings()`, a known source-text failure
  listed in `test.md` W14.
- Not run: the full suite, and nothing on a device.

## Not fixed yet

- Findings 10, 11, 16, 17, 18, 22, 24 are "plausible" only and
  need a runtime check first. Finding 10 needs an owner decision and a Final
  Cut import.
- Finding 23 (latent, no app caller): not started.

## Remaining gates

- Device check of the marker flag colour and of an exported typing-effect
  SRT in a player.
- Device check of the save path: edit in editing mode, background, force
  quit, reopen (finding 1); edit, background before any save, force quit,
  reopen and see the edit restored (finding 2); Noise Filter, open Media
  Manager, save, reopen (findings 3 and 7).
- Commit was not requested.

## Negative check of merged S2 and WAVSLD fixes (run13neg, 2026-11-29)

All four merged fixes were switched off at once in main (`cancelBoundaryDrag()`
in `cancelInterruptedBoundaryDrag`, the pinch cancel on uninstall, the
`tracks.count > 1` waveform mix gate set to `> 99`, `bind(uiView)` in
`updateUIView`). All five new tests failed (`Reports/REVFIX1128/run13neg.log`):
`interruptedBoundaryTrimIsCancelledByItsOwnHandleOnly()`,
`removingTheOwnerMidPinchCancelsThePinch()`,
`waveformKeepsTheSecondLaneOfATransitionComposition()`,
`combinedWaveformKeepsTheSecondLaneOfATransitionComposition()`,
`updateRebindsCallbacksAndMetricsOnTheMountedTrackView()`. The four files were
restored from copies; `git diff` on them is empty.

## Finding 11 merged (VADCAN1128 v2, 2026-11-29)

`wired/vad-cancel-2` `04c847170` merged as `70a421500` after the first
version was reverted. Evidence: run20vad2 (positives), run21vadnegA,
run22vadnegB; see `Reports/WIREDQ1128/result.md`.
