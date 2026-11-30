# SEGEDT1130 — subtitle edge dragged into silence overlaps the silence row

Owner report 2026-11-30 (iPad, build 380): subtitle segment editing errors out.

## Observation (device, read-only)

- `screen1.png`: "선생님" 00:02.57–00:04.07; the next silence row still
  00:03.22–00:06.22; warnings "타이밍을 수정했습니다" / "타이밍이 겹칩니다".
- Log 15:06 UTC: `pairedBoundary` start drag 107→154 committed correctly.
  Then a `diamondMove` on the end edge 193→244 committed with
  `direct_timing_materialization=true`, changed span 2..2 only. The silence
  row (193–373) kept its start. Later taps on it: `silence_gap_touch_inert`.

## Cause (reproduced)

- An edge whose neighbour is a silence row counts as detached, so the track
  uses `.diamondMove` (`SubtitleFrameTrackView.swift:2296-2303`).
- `resolvedDetachedDiamondAdjustment`
  (`SubtitleBoundaryAdjustment+Paired.swift:256`) clamps the edge between the
  neighbouring real subtitles and writes only the dragged subtitle's range.
  It skips silence rows when clamping and never resizes them.
- Recognition stores silence as real rows (`isGap`, source
  "WhisperKit Progressive Silence"). So the subtitle grows into a stored
  silence row that keeps its old range: overlap, and the overlap warning.
- `finishSubtitleBoundaryDrag` commits through the direct fast path
  (`directlyAdjustedBoundaryDragRows`), which writes `changedRanges` only, so
  nothing re-materializes the silence row afterwards.

## Evidence

- `repro-test.patch` (`diamondMoveIntoStoredSilenceRowLeavesNoOverlap`):
  speech 0–30, stored silence 30–90, next 90–120; diamond end → 45.
  `repro1.log`: fails, silence still starts at 30 and
  `overlappingSubtitleIDs` is not empty (13 tests, 2 issues). The test is not
  in the tree (it would fail until the fix lands).
- Not a 380 regression: the diamond policy dates from 2026-08-01
  (`252334008`), first-class silence rows from 2026-08-16 (`48871d523`).

## Second report (same session): "segment move does not work"

- Log pulled again at 15:18 UTC (`move/`): no gesture after 15:07. The two
  drags at 15:06 (start edge 107→154, then end edge 193→244) are the move the
  owner made by hand; the second one is the overlap above. No long-press
  segment move was attempted, so there is no separate move failure in the log.

## Fix (owner "수정 진행", 2026-11-30)

- `SubtitleBoundaryAdjustment+Paired.swift`: `resizeStoredSilenceRows` runs in
  `resolvedDetachedDiamondAdjustment`. A silence row the edge enters is
  trimmed; one left under 0.1 s (or swallowed) is removed; the silence row
  that touched the edge follows it when the edge retreats.
- `SubtitleTimelineRows.swift`: `overlapTolerance` (1 µs) in the three
  overlap comparisons. A 0.1 s row ends at `start + 0.1`, a few ulps past the
  frame-grid start of its neighbour, and was reported as an overlap
  ("타이밍이 겹칩니다") although the rows only touch. The ripple duration
  edit produced the same false warning.
- Tests: `ContentViewModelDragTransactionTests`
  (`diamondMoveIntoStoredSilenceRowLeavesNoOverlap`,
  `diamondMoveKeepsStoredSilenceContiguousAndRemovesASwallowedRow`) and the
  new sweep `SubtitleBasicEditInvariantSweepTests`.

## Basic edit sweep (model level, 30 fps, two documents)

Each case: fresh model, one edit, then structure check (sorted, unique IDs,
no empty row, no overlap in frames, no overlap warning) and one undo that must
restore the document exactly. `sweep5.log`:

| Group | Cases | Changed | Result |
|---|---|---|---|
| Single-edge, single-edge-move, diamond drags on speech rows | 666 | 604 | clean |
| Segment move | 110 | 74 | clean |
| Split, delete, silence delete/convert/add | 41 | 41 | clean |
| Ripple duration edit | 48 | 48 | clean (10 run past the video end: warned by design) |
| Paired drags on speech rows | 222 | 56 | 2 fail (R1) |
| Edge drags on silence rows | 320 | 284 | 8 fail (R2) |
| Time popup (`updateSubtitleTimingFrames`) | 96 | 96 | 27 fail (R3) |
| Merge | 6 | 6 | 2 fail (R4) |

Undo restored the document in every changed case.

Findings of the first sweep (`sweep5.log` numbers above), all fixed below:

- R1: a paired boundary released far past its neighbour (A.end 107→507,
  B.start 107→0) squeezed the following rows to 0.1 s and landed a subtitle on
  a stored silence row. Whether the gesture layer can deliver such a target
  is not checked.
- R2: dragging a silence row's start edge 3 frames left rippled everything
  left; the leading silence row (4 frames) dropped under 0.1 s and was padded
  back over the first subtitle.
- R3: the time popup committed a typed time that reached into a stored
  silence row (15 cases; `ContentView.swift:2954` is the caller).
- R4: merging two subtitles across a stored silence row kept that row inside
  the merged subtitle.

## Fix of R1–R4 (owner "전부 수정", 2026-11-30)

Common cause of R1 and R2: `SubtitleSegment.updatingTiming(start:end:)` pads
every row to 0.1 s, so a silence row an edit shrank to 0–2 frames was padded
back over the subtitle beside it.

- `SubtitleTimelineRows.storedSilenceRowSurvives`: a silence row under 0.1 s
  is removed. `fittingStoredSilenceRows(in:fps:)`: each stored silence row is
  clipped to the room between the subtitles before and after it.
- `SubtitleBoundaryDragging.swift` `adjustedRows`: applies both.
- `ContentViewModel+SubtitleDrag.swift`: both direct commit paths return nil
  when a changed silence row would not survive, so the full path runs.
- `ContentViewModel+SubtitleMerge.swift`: fits after the merge; the undo
  `afterRange` now uses the real row count (it assumed exactly one row less
  and lost a later silence row on undo).
- `ContentViewModel+SubtitleSegmentEdit.swift` (time popup): fits after the
  typed timing. My decision: an overlap with another subtitle is still
  committed as typed and warned (12 cases in the sweep, pinned as such).
- Doc: `boundaries/editor-timeline.md`, "Stored silence gives way".

Evidence:

- `fixall5.log`: 453 tests in 15 suites passed; every sweep group reports
  `violations=[]` except the 12 typed subtitle-on-subtitle overlaps.
- `neg2.log` (`fitsStoredSilenceRows = false`): paired 2, silence edge 8,
  time popup 15 and merge 2 failures return. Source restored.
- `full381.log`: 2136 tests in 88 suites passed (the 87 suites of
  `PLYSTT1129/full380` plus the sweep).

## Not covered

- Text edits, multi-select edits, edit-mode pan, tab timing, NLE clip edits
  and gesture-layer clamping are outside this sweep.
- The overlap already in the owner's project stays until undone or re-dragged.
- Release stack gate: not run for 381.

## Device (iPad Pro, 2026-11-30)

- Backup before install: `/Volumes/QUEHDR1125/backup/CUT381-finalier-20261129T160541Z`
  (4,209 files, `.sha256` beside it).
- `device-build.log`: Debug 00.03.75 (381) BUILD SUCCEEDED. Installed over
  (`install.log`), readback `FINALiER com.taption.studio 00.03.75 381`,
  launched (`launch.log`), screen `after-launch-381.png`.
- No edit was performed on the device by this session; the fix is unobserved
  there until the owner's hand check.

## Remaining gates

- Owner hand check on the iPad (`docs/planning_queue/test.md`).
- Commit on request.
