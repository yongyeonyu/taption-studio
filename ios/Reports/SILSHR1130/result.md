# SILSHR1130 — silence row: the shrink arrow does nothing; shrink should trim and leave a new silence row

Owner report 2026-11-30 (iPad, 00.03.75 (381)): with a subtitle next to a
silence row, the silence row's own arrow cannot shrink it, while the
subtitle's arrow can extend the subtitle. Requested: shrinking trims the
silence row and the freed space becomes a new silence row.

## Cause (device log `latest.jsonl`, screenshot `now.png`)
- 22:59:17–22:59:25Z: four presses on the selected silence row's end arrow.
  Each is `silence_gap_overlay_hit_test claimed=true` → `touch_phase began`
  → `cancelled` after about 15 pt of travel. No `subtitle_boundary_drag_*`
  row for the silence row: its arrow never got the touch.
- `TimelineSilenceAddTouchOverlayView` claims every point of a gap tile
  (tap "+", hold to move, otherwise lane pan), and the silence row's arrows
  are drawn inside that tile.
- Second finding (source): had the drag started, a shrink rippled every row
  on that side (`resolvedSilenceBoundaryAdjustment`), moving the neighbour
  subtitle. Only the leading silence row trimmed locally.

## Fix
- `TimelineSubtitleSegmentTouchSelectionPolicy.gapArrowPassThroughRects`
  (new) + `arrowPassThroughRects` on the overlay: the strips under a silence
  row's visible arrows are not claimed, so the arrow handle receives the
  press. A tile narrower than three strips keeps the whole tile.
  `SubtitleFrameTrackView.swift` passes the rects.
- `SubtitleBoundaryAdjustment+SingleEdge.swift`: a shrink (target strictly
  inside the row, no adjacent silence row on that side) trims that row only.
  Neighbours keep their frames; the timeline derives a silence row for the
  freed frames. Expansion and the shared seam between two silence rows are
  unchanged. Switch: `silenceShrinkIsLocalTrim`.

## Acceptance
1. End arrow of a silence row dragged inward: row shortens, next subtitle
   stays, a new silence row fills the freed space; undo restores.
2. Same for the start arrow and the previous subtitle.
3. "+" tap, hold-to-move and lane pan still work in the middle of the tile.

## Evidence
- Simulator `fix1`: 61 tests in 5 suites passed (`SilenceRowShrinkLocalTrimTests` 4,
  `SubtitleBasicEditInvariantSweepTests`, `TimelineLaneSilenceAddHitTargetTests`,
  `VolumeSliderInputExclusivityTests`, `ContentViewModelDragTransactionTests`).
- Negative `neg1` (`silenceShrinkIsLocalTrim = false`): both shrink tests fail
  (the neighbours move, no new silence row); source restored.
- Complete simulator unit run `full381b`: 8,516 Swift Testing tests in 667
  suites, 3 failing tests. (1) `silenceRightBoundaryRipples…` pinned the old
  ripple-on-shrink rule: rewritten as `silenceRightBoundaryShrinkTrimsOnlyTheSilenceRow`,
  `fix2` 145 tests in 2 suites pass. (2) `burnedExportKeepsItsThreeDeviceFindings()`
  and (3) `trackpadRouteRowIsEmittedOncePerGestureNotPerSample()` are source-text
  pins that fail on committed `fd890129b` as well (the pinned string is absent
  from `HEAD:HardwareVideoEncoder.swift`; `HEAD:TimelineTrackpadView.swift` has
  12 calls, the test expects 11). I stopped the run when it entered the
  simulator UI tests (exit=75), so no UI test result.
- iPad: backup `/Volumes/QUEHDR1125/backup/SILSHR1130-finalier-20261129T233302Z`
  (4,213 files, sha256), Debug build succeeded, installed over, readback
  `00.03.75 381`, launched (`after-launch.png`).
- The work volume image `QUEHDR1125.sparsebundle` was found detached and was
  re-attached (mount only).

## Remaining gates
- Owner hand check on the iPad: drag a silence row's arrow inward, both ends.
- The touch pass-through itself is covered by a view-level test, not observed
  on the device by me.
- A silence row narrower than three arrow strips keeps the old behaviour (no
  reachable arrow).
- The two pre-existing source-pin failures are not fixed.
- Commit on request.
