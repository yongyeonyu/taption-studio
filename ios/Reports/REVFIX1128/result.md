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

- Findings 9, 12, 13: small and confirmed; next in line.
- Findings 6, 10, 11, 14, 16, 17, 18, 21, 22, 24 are "plausible" only and
  need a runtime check first. Finding 10 needs an owner decision and a Final
  Cut import.
- Findings 4, 19, 20, 23: not started.

## Remaining gates

- Device check of the marker flag colour and of an exported typing-effect
  SRT in a player.
- Device check of the save path: edit in editing mode, background, force
  quit, reopen (finding 1); edit, background before any save, force quit,
  reopen and see the edit restored (finding 2); Noise Filter, open Media
  Manager, save, reopen (findings 3 and 7).
- Commit was not requested.
