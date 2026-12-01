# PROPTS1130 — property tests for fixed bugs, invariant search, edit cost measurement

Owner request 2026-11-30: turn fixed bugs into property tests, find implicit
invariants and prove them or find counterexamples, make it faster, all
measured.

## What was added

`ios/TaptionTests/Property/SubtitleEditPropertyTests.swift` (seeded; every
failure prints its seed and the edit list, so it replays exactly).

| Suite | What it checks | Kind of evidence |
|---|---|---|
| `SubtitleEditSequencePropertyTests` | Random documents, random sequences of 8 edits (4 boundary drag kinds, move, duration ripple, split, delete, merge, silence delete/convert/add). After each edit: unique ids, positive length, start order, no overlap, no overlap warning, speech rows and text kept. Then the whole sequence unwinds by undo and replays by redo. Generalizes SEGEDT1130, SILSHR1130. | Random search: 2,500 documents, 20,000 edits |
| `SubtitleDamageScanPropertyTests` | Healthy documents carry no structural finding (2,000). The repair keeps every row and its text, leaves repaired rows positive, never makes structure worse, settles when repeated (3,000 damaged documents, 2,842 with a repair). DMGREP1130 and the frame-143 history. | Random search |
| `FiniteDomainPolicyProofTests` | Editor modal block = OR of all 7 surfaces (all 128 combinations, DMGREP1130). Frame -> seconds -> frame is the identity for every frame of 4 hours at 9 frame rates in 3 rounding modes. Playback rate stays in its band and follows the slide (PLAYRT1129). Clip body button never seeks during or right after a pan (WAVJMP1129). | Enumeration of the whole domain for the first two; dense sampling for the others |
| `SubtitleEditScalingMeasurementTests` | Cost of scan, open, boundary commit and undo at 500 / 2,000 / 8,000 rows. | Measurement |

No proof tool exists for this Swift code. "Proved" here means every value of
a finite domain was checked. Everything else is a search that found no
counterexample; it is not a proof.

## Counterexamples found and fixed

First run (`prop1`): 18 violations in 500 documents. After fix 1 and 2
(`prop2`): 1. Wider search (`prop3`, 2,500 documents): 6. After fix 3
(`prop4`): 0 in 2,500 documents and 20,000 edits.

1. **Drag and move releases padded a row shorter than 0.1 s back to 0.1 s.**
   The adjustment rules allow a row already at or under 0.1 s to shrink to one
   frame (owner directive 2026-07-29), and a move can leave a 1-2 frame
   silence row. The commit wrote rows through the seconds seam
   `updatingTiming(start:end:)`, which pads to 0.1 s, so the row ran over its
   neighbour. Smallest case: 50 fps, `_[0,13) S0[13,138) S1[139,152) _[152,228)`,
   move S1 to frame 19 -> `_[151,156)` over `_[152,228)`.
   Fix: seven commit sites write on the frame grid
   (`updatingTiming(startFrame:endFrame:fps:)`); a move drops a silence row it
   left under 0.1 s (same rule as SEGEDT1130).
   Files: `SubtitleBoundaryDragging.swift` (3), `SubtitleBoundaryAdjustment+Paired.swift` (1),
   `ContentViewModel+SubtitleDrag.swift` (3).
2. **The ripple shift after a duration edit padded short rows the same way.**
   Fix: `applyRippleShift` moves a row shorter than 0.1 s on the frame grid
   with its length kept. File: `ContentViewModel+VoiceInput.swift`.
3. **Duration edit worked in seconds.** At 59.94 fps 0.1 s is 5.994 frames, so
   the rows after the edited one left the frame grid and were reported as
   overlapping (5 cases). A row shorter than 0.1 s that was lengthened pushed
   the rows after it by less than it grew (60 fps, `New[0,2)` to 22 frames
   moved the next row by 16, not 20 -> 4 frames of overlap).
   Fix: `applySubtitleDurationWithRipple` computes length and shift in whole
   frames. File: `ContentViewModel+SubtitleSegmentEdit.swift`.
   Behavior change: at 59.94/29.97/23.976 fps the shortest length this edit
   gives is the next whole frame above 0.1 s (6 frames = 0.1001 s at 59.94).

No counterexample: damage scan and repair, frame round trip, modal block,
playback rate, clip body button.

## Speed, measured (simulator, Debug, `prop1`)

| Step | 500 rows | 2,000 rows | 8,000 rows | Growth for 16x rows |
|---|---|---|---|---|
| Boundary commit + derived state | 3.58 ms | 13.40 ms | 52.80 ms | 14.8x |
| Open + derived state | 2.96 ms | 8.47 ms | 31.24 ms | 10.6x |
| Damage scan | 0.91 ms | 3.90 ms | 15.65 ms | 17.2x |
| Undo + derived state | 1.66 ms | 6.05 ms | 23.97 ms | 14.4x |

All four grow linearly with row count; none is quadratic. There is no 100x
to be had in these paths, and none was claimed. The measurement test now
fails if any of them grows 64x or more for 16x the rows.

## Evidence

- `prop1.log` first run, 18 violations; `prop2.log` 1; `prop3.log` 6;
  `prop4.log` "Test run with 2 tests in 1 suite passed", violations `[]`.
- `full1.log`: whole unit target after the fixes. 673 XCTest cases, 0 failures
  (27 skipped); 8,468 Swift Testing cases passed; 1 failed:
  `VideoCutAnalysisWindowedRunnerTests/pressuredRunRecoversInsideTheOriginalWindowAndKeepsAuthoredNTSCFrames()`
  hit its 600 s time limit while three sessions were building (load 143).
- `cut1.log`: that test alone, load 3.7: passed after 165.3 s. The timeout was
  machine load, not this change.

## Remaining gates

- Not on a device: all of the above is simulator evidence. The iPad run
  (`ios/Reports/IPDGAT1130/result.md`) ran 0 tests: unit tests load only
  inside `com.taption.studio` (not allowed without the owner's backup and
  approval), and UI tests stopped at the iPad's Enable UI Automation passcode
  sheet.
- Not covered by the search: typed time fields (they commit overlaps on
  purpose and warn), selection (multi-row) move, clip/NLE edits, source-backed
  projects, playback, export, batch queue, speech.
- Only the fixes listed in "What was added" were turned into properties; the
  other reports in `ios/Reports` (UI layout, keyboard, playback start, queue
  panel, stack budget) are not pure rules and keep their existing tests.

## Package counterexamples (found by `PKGPRP1130`, verified and fixed here)

Report of the search: `ios/Reports/PKGPRP1130/result.md` (5 packages, 6 test
files, about 40 properties). Three counterexamples; each checked against
source before acting.

1. **`SpeechCleanupCandidateDetector.cutPlan` ran a cut on to a later locked
   range.** One silence candidate `10..<20` with a lock at `30..<40` gave
   `10..<30`. Confirmed in `complement(of:within:)`. Not reachable in the app
   today: the only caller (`SpeechCleanupState.swift:84`) passes no locked
   ranges. Fixed: the loop stops at a range that starts at or past the end.
2. **A filler cue or word wholly past the end of the video produced an empty
   candidate.** Fixed: such a candidate is not emitted.
   File for 1 and 2: `ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/SpeechCleanupCandidateDetector.swift`.
   The five `withKnownIssue` markers for them are removed.
   Evidence: before, `PKGPRP1130/run2-TaptionSpeechPolicy.log` "49 tests ...
   passed ... with 5 known issues"; after, `pkgfix1-TaptionSpeechPolicy.log`
   "Test run with 49 tests in 8 suites passed".
3. **`TaptionFinalierJSONValue.double(2)` reads back as `.int(2)`.** Not
   fixed: the value and the bytes are kept, only the case changes, and the
   code lives in the separate `finalier-kit` repository. Its two tests stay
   marked as known issues there.

Open from that run: `TaptionCoreEngine`
`NLEClipEditProjectionCacheTests/denseProjectionMaterializesInLinearTime()`
fails its wall-clock limit (p95 <= 8.333 ms) in every run of that session,
all taken while the Mac load was 90 or higher. Not rerun on a quiet Mac, so
whether it is load or a real slowdown is not known.

iPad session simulator rerun of the suites here
(`IPDGAT1130/sim-unit.log`): "Test run with 27 tests in 8 suites passed",
violations `[]`, same linear growth.

## Second pass, 2026-11-30 afternoon (simulator only; the iPad passcode sheet was not answered)

### Multi-row selection move added to the search: one more counterexample, fixed

`SubtitleEditSequencePropertyTests/randomEditSequencesWithSelectionMovesStayWellFormedAndUnwind()`
mixes range selections (made with `SubtitleSegmentSelectionActionState.resolve`,
the long-press drag's own resolver) moved as one block into the same edit
sequences; seeds 20,000..<21,500, 7 frame rates.

4. **A selection move left stored silence rows under the moved subtitles.**
   The move places subtitles only; a stored silence row that was not selected
   stayed where it was. `sel1`: 833 of 1,500 documents (all with stored
   silence). Smallest: 60 fps, `_[0,11) S0[11,34) _[34,62) S1[92,…)`, move the
   3-row selection to 0 -> `_[0,11)` under `S0[0,23)`.
   Fix in `SubtitleBoundaryAdjustment.movedSelectionRows`
   (`SubtitleBoundaryDragging.swift`): after the write, every unselected
   silence row is clipped to the room between the rows around it and removed
   when under 0.1 s (SEGEDT1130 rule). A selected silence row travels with the
   block and counts as solid. `sel2` (clipped against subtitles only): 97 left,
   all silence on silence; `sel3`: 0 in 1,500 documents.
   The live drag preview is unchanged; the silence gives way on release.
   Negative check: `SubtitleTimelineRows.fitsStoredSilenceRows = false`
   restores the old result (`sel1` is that state).

`sel3.log`: integer fps 1,500 documents / 12,000 edits, broadcast fps 1,000 /
8,000, selection moves 1,500 / 12,000; violations `[]` in all three; "Test run
with 3 tests in 1 suite passed".

### Timing test from PKGPRP1130, rerun alone on a quiet Mac

`dense1-TaptionCoreEngine.log`, load 2.3:
`NLEClipEditProjectionCacheTests/denseProjectionMaterializesInLinearTime()`
passed, p50 2.59 ms, p95 2.88 ms, max 3.07 ms (limit 8.333 ms). The earlier
failures were machine load.

### Builds and whole-target runs on this tree (simulator `E71E995E…`, iPad Pro 13-inch)

- `full2.log`: whole unit target after every fix above. 673 XCTest cases,
  0 failures (27 skipped); "Test run with 8529 tests in 671 suites passed …
  with 1 known issue" (the accepted `releasedModelDoesNotOutliveItsCombinedRun`).
  Load 138 at the end; no timeout this time.
- `stack1.log`: `check_release_stack.sh` — Release build of this tree and
  "Release stack gate passed: 1 test(s) at 896 KB". Simulator with a lowered
  stack, not a device.
- `build_localization.py check`: passes. `inventory_app_brand.py --check`:
  exit 1 with 27 user-visible legacy names; none is in a line this tree
  changed (pre-existing).

### Simulator UI tests (`ui1`, `ui2`, `host1`, `bug007a`) — no product verdict from the failures

`ui1.log`, scheme `Taption`: 10 run, 5 passed, 1 skipped, 4 failed.
Passed: `BasicFlowSmokeUITests/testBasicFlowLoadPlaybackSeekMoveSplitAndAutoCaptionMenu`,
`BasicInteractionCoverageUITests/testPhysicalClipBodyDragReleaseKeepsPlayheadOffClipStart`
(WAVJMP1129), `ProjectOpenVideoLoadUITests/testOpeningProjectLoadsVideoAndPlayheadIsUsable`,
`TimelineLaneSilenceAddDiamondUITests` (2; 1 skipped).

| Test | Where it stopped | Reading |
|---|---|---|
| `testBasicFlowEditModeTypeAndExit` (`ui1`, again alone at load 9 in `ui2`) | line 263, no `field.edit_mode_overlay_text.*` | The UI snapshot shows `field.subtitle_timeline_text.1` focused and the keyboard frame with height 0: this simulator shows no software keyboard, so the touch-widget overlay is not the editing surface. Environment, not a verdict. |
| BUG-007 `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce` (`bug007a`, `Taption Tests` host) | line 8007, tap on "Hide keyboard" | The test now accepts `field.edit_mode_overlay_text.*` (stale selector fixed in `TaptionUITests.swift`) and passes its precondition; the Hide button is reported at y 1371, below the screen, so the tap fails. No verdict; needs the iPad. |
| `testPhysicalPlaybackRateButtons…`, `…BoundaryArrowDrag…`, `…DiamondHandleDrag…` (`ui1`) | "Faster button missing while playing", "missing row.subtitle_segment.2" | Device-only. On a simulator `launchFixture()` sets `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`, so Play does nothing: the app log of the rerun (`ui3`) has no `play_requested` after the tap. Harness, not a verdict. |
| the same three plus the clip-body test in the `Taption Tests` host (`host1`) | "editor not ready: panel.global_canvas missing" | On a simulator the host stays on its Test Console; the staged-fixture launch is device-only in this suite. Harness, not a verdict. |

### Parallel work started from this session (both uncommitted)

- `RELAY1130`: `tools/finalier-ai-relay/` built locally. Rerun here:
  `node --test` 71 passed, 0 failed. Not deployed, no secret, no network.
  App Attest key registration is not built (`/v1/attest` fails closed).
  Report `ios/Reports/RELAY1130/result.md`.
- `PencilStrokeClassificationPolicy` (new files in `TaptionSpeechPolicy`):
  `zigzag1-TaptionSpeechPolicy.log` "Test run with 77 tests in 13 suites
  passed" (49 before). No app wiring.
- Not this run's file: `ios/Packages/TaptionVideoOutputKit/Package.resolved`
  is untracked (written by a package test run); do not commit it.

## Merged BYOA state (merge2/merge3, 2026-11-30)

- `merge2` (`-only-testing:TaptionTests`, tree of merge commit `22867e344`):
  XCTest 673 executed, 27 skipped, 0 failures; Swift Testing 694 tests, 1
  failure: `thirtyMinuteThousandSubtitleReorderKeepsEveryCueWithItsClip()`
  p95 above 4.167 ms (`NLESubtitleTrimSyncTests.swift:766`) at load ~517.
- `merge3` (that selector alone, same tree, load ~230-280): 1 test passed.
- Verdict: load-induced timing failure, not a regression; the merge touches no
  NLE/timeline source.

## Full rerun after the BYOA merge (`full4`, 2026-11-30 23:24 - 12-01 00:15)

Tree `fc2f8baae` plus the play-progress and Keychain fixes (committed next as
`327bd125f`). Simulator `SPKLAN1128-iPad`, load average 100-250.

- Swift Testing: 8556 tests in 679 suites passed, 1 known issue. The two new
  tests (`seekAfterPlayDropsTheProgressCheck()`,
  `unreadableKeychainIsReportedInsteadOfShownAsNoKey()`) are among them.
- XCTest: 673 executed, 27 skipped, 3 failed, all in
  `PermissiveCodecIntegrationTests` (AV1/VP8/VP9 WebM to HEVC):
  - `testDav1dTranscodesBundledAV1VideoToHEVC`: "Timed out waiting for the
    H.265 writer." (`AV1Dav1dVideoOnlyHEVCTranscoder`, 15 s wait for
    `isReadyForMoreMediaData`).
  - the two WebM-with-audio tests: Cocoa error 4 (file missing) on the
    `webm-video-*.mp4` intermediate, which the mux opens after the video-only
    pass; consistent with the same writer stall leaving no file.
  - Classification: load-induced (software HEVC writer on the simulator at
    load ~250), not tied to the changes. Not yet proved by a low-load rerun:
    `codec1` lost the work volume (Mac restart unmounted `QUEHDR1125`),
    `codec2` was stopped to free the build lock for the iPad passcode run.

### Codec rerun at low load (`codec3`, 2026-12-01 00:36–00:39Z)

- `run_codec3.sh`, `-only-testing:TaptionTests/PermissiveCodecIntegrationTests`, same simulator and tree as `full4` plus the working tree. Load 8 at start.
- All 10 tests passed, including the three that failed in `full4` (`testDav1dTranscodesBundledAV1VideoToHEVC` 2.7 s, AV1 WebM with AAC 2.6 s, VP8/VP9 with AAC 10.4 s). The `full4` failures were load-induced; classification confirmed.

### Release stack gate (2026-12-01)

- `ios/Scripts/check_release_stack.sh` on `327bd125f` plus the working tree (test, relay and report edits only; no app source change since that commit), simulator `SPKLAN1128-iPad`, DerivedData `/Volumes/TaptionScratch2/dd-relstack`: "Release stack gate passed: 1 test(s) at 896 KB". Log copy `relstack-test.log`.
