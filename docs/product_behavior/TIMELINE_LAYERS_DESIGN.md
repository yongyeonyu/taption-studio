# Timeline layers and unified clip drag

Status: stage 1 (in-place clip reorder) is in source, not yet proven on a
device. Stages 2 to 5 are design only. Request `LAYDRG1205`, owner decisions of
2026-12-05. The full benchmark and review are in the plan document:
<https://claude.ai/artifact/SR9jwCAAPApAViEcrxnpZQ>. This file is the record the
repository keeps; `docs/planning_queue/ACTION_ITEMS.md` points here.

## Owner decisions (2026-12-05)

1. The number of tracks is not limited. Vertical scrolling and lane folding are
   therefore required from the first stage that draws a second lane.
2. Clips reorder in place on the main timeline, and the separate Clip Edit mode
   is deleted.
3. Drag unification ships first. Layers follow in later stages.

This reverses the earlier boundary that FINALiER does not grow general
multitrack editing (`FEAT-011`); `FEATURE_BOUNDARIES.md` records the new one.

## Stage 1: one drag contract for clips and subtitle segments

A clip body follows the subtitle-segment body contract in
`SUBTITLE_SEGMENT_UX_SCENARIO.md`:

| Rule | Value | Owner |
|---|---|---|
| Hold to lift | 0.4 s, at most 18 pt of travel | `SubtitleSegmentLongPressMergeGesturePolicy` through `NLEClipInPlaceReorderPolicy` |
| Real horizontal movement | 24 pt | same |
| Slot decision | entry layout only: moving later passes a neighbour when the dragged trailing edge crosses that neighbour's entry centre, moving earlier when the leading edge does | `NLEClipInPlaceReorderPolicy.destinationIndex` |
| Edge scrolling | left 0 to 20 % and right 80 to 100 % of the viewport, fixed 360 pt/s, never before real movement | `NLEClipInPlaceReorderPolicy.edgeScrollVelocity` |
| Live preview | clips, waveform and subtitles shift at display cadence | existing clip reorder session (`ClipReorderModeCoordinator`, `ContentViewModel+NLEClipReorderMode.swift`) |
| Commit | once, on release: one document change, one undo step | `ContentView.endNLEClipInPlaceReorder` |
| No-op | lift without a move, or a return to the entry slot, changes nothing | same |
| Cancel | a system interruption restores the entry document | same |

The gesture is `NLEClipStripView+InPlaceReorder.swift`. It is attached to the
clip's name bar; a drag without the hold keeps scrubbing. The session is the
one Clip Edit used, opened without that mode's presentation, so the transition
question ("this order removes N transitions") and conflict handling are the
same code.

Known limits of stage 1, each an item for the device pass:

- At overview zoom only the selected clip draws a name bar, so only it lifts.
- After a release that followed edge scrolling, the playhead returns to where
  it was when the clip lifted.
- The lifted copy is a tinted chip with the clip's name, not a thumbnail.

Magnet snapping is not part of a slot reorder. The BOKKI Editor feel (10 pt
reach, release at 1.6 times the reach, rank cut boundary > playhead > layer edge
> timeline end, one haptic per grab, the dragged piece excluded) is ported with
the first free-position drag, which is stage 3. FINALiER's existing magnet
(`SubtitleBoundarySnapping`) stays the single owner; it gains the release
factor there.

## Stages 2 to 5 (design only)

| Stage | Content | Gate |
|---|---|---|
| 2. Format and engine | `overlays` and `audio_clips` in `finalier-kit` as optional keys with documented defaults, any number of lanes, both readers; BOKKI Editor reads and preserves them. Composition engine learns to mix lanes. No visible change. | round-trip with BOKKI Editor, old projects unchanged |
| 3. Sound lanes | music, effects and narration lanes below the main clip; add, move, trim, delete, volume, fades; vertical scrolling and lane folding; magnet port | owner decides free or Pro before this stage starts |
| 4. Overlay lanes | video and picture lanes above the main clip; position and size on the preview; moving a clip between the main track and a lane | export re-encodes only where lanes overlap |
| 5. Polish | region-wise re-encode, FCPXML lanes, Help, iPhone | physical pass |

Invariants that hold through every stage: the main track keeps lossless
smart-cut wherever no lane overlaps; source media is never altered; subtitle
timing and SRT/WebVTT output do not depend on lanes; timeline core keeps one
writer; lane header controls are icon-only with their meaning in the
accessibility label and in Help.

Help for all of this is collected in `docs/help_backlog.md` and written when
the Help is rebuilt.
