# LAYDRG1205 — unified clip drag (stage 1 of timeline layers)

Owner request 2026-12-05: make dragging on a clip segment behave like dragging
on a subtitle segment, bring over the BOKKI Editor drag feel, and add NLE-style
layers. Owner decisions the same day: unlimited tracks, in-place reorder with
Clip Edit mode deleted, drag unification first and layers in later stages. On
2026-12-06 the owner asked to finish the current stage and merge it.

Plan and benchmark: <https://claude.ai/artifact/SR9jwCAAPApAViEcrxnpZQ>.
Repository record: `docs/product_behavior/TIMELINE_LAYERS_DESIGN.md`.

## Cause

Clips could only be reordered inside a separate Clip Edit mode (a thumbnail
panel opened from the special column) or with keyboard shortcuts. A clip body on
the timeline only tapped and scrubbed, while a subtitle segment body lifts after
a hold and reorders where it stands. Two contracts for the same gesture.

## Solution

- `Core/Engine/Policy/NLEClipInPlaceReorderPolicy.swift`: UI-free slot decision
  from the entry layout, frame delta including edge-scrolled distance, and the
  edge-scroll velocity. Hold duration, travel limit, bands and speed are the
  subtitle-segment values, read from `SubtitleSegmentLongPressMergeGesturePolicy`.
- `UI/Release/NLEClipStripView+InPlaceReorder.swift` and hooks in
  `NLEClipStripView.swift`: long press then drag on the clip name bar, a lifted
  chip that follows the finger, edge scrolling, one haptic on lift and one per
  slot change. The scrub pan yields while a clip is lifted.
- Callbacks `onBegin/onMove/onEndNLEClipInPlaceReorder` through
  `WaveformPanelView`, `TimelineContexts`, `EditorCanvasView*` to `ContentView`.
- `ContentView`: opens the existing cancelable reorder session without
  `isClipReorderModeActive`, so no mode presentation mounts. Release settles
  and commits once; a lift that never moved closes without touching the
  document (`ClipReorderModeCoordinator.didApplyMove`); cancel, a return to the
  entry order and a conflict restore the entry document; an order that breaks a
  transition asks through the existing alert.
- Clip Edit entry removed: the button, its glyph and its parameters in
  `TrackpadSpecialTouchAreaView.swift` and its three call sites. The mode can no
  longer be entered. Its presentation code is still in the tree (Housekeeping
  item in `ACTION_ITEMS.md`).
- Help: only anchors changed (`HelpTourCatalog.swift`: `specialClipEdit` and
  `clipReorder` no longer point at the removed button). Copy is not rewritten;
  notes are in `docs/help_backlog.md`.
- XCUI tests `testNLEClipReorderArrowMovesSelectedThumbnailForcedFixture` and
  `testNLEClipDragDropMovesFirstClipAfterFollowingForcedFixture` drove the
  removed mode and were deleted. No XCUI test drives the new gesture yet.

Not done in this stage: magnet release factor from BOKKI Editor (a slot reorder
does not snap to frames; ported with the first free-position drag, stage 3),
removal of the unreachable mode presentation code, layers (stages 2 to 5).

## Acceptance criteria

1. Hold 0.4 s on a clip name bar lifts it; a drag without the hold scrubs.
2. Clips, waveform and subtitles shift live; release commits one undo step.
3. Lift without a move and drag-and-return change nothing.
4. Edge bands scroll at 360 pt/s only after real movement.
5. Interruption restores the entry order.
6. No Clip Edit entry button.

## Evidence

Simulator only (shared iPad simulator `SPKLAN1128-iPad`, iOS 27.0, Debug,
DerivedData `/Volumes/TaptionScratch2/LAYDRG1205/dd`), base `8e09359c4` plus
this change. Logs and result bundles are beside this file.

- Build: the test build compiled (`sim1.log`).
- `sim1` (9 suites, 282 tests): one failure, which was this change's own
  new source pin written with different line breaks than the source. No other
  failure in `NLEClipInPlaceReorderPolicyTests`,
  `NLEClipStripTimelineLayoutTests`, `ClipReorderModeCoordinatorTests`,
  `TrackpadSpecialTouchAreaViewTests`,
  `EditorInputCallbackVisibilityContractTests`,
  `TaptionArchitectureBoundaryTests`, `BottomMenuPresentationTests`,
  `HelpTourCatalogTests`, `HelpPracticeTutorialTests`.
- `sim2` after correcting that pin (`NLEClipStripTimelineLayoutTests`,
  `NLEClipInPlaceReorderPolicyTests`): 105 tests in 2 suites passed. A first
  attempt failed at link on a damaged object in this run's DerivedData
  (`VideoCutAnalysisExecutionPolicyTests.o`, the known work-volume fault); the
  object was deleted and rebuilt.
- `sim3` on the branch after merging `origin/main` (`a4a623cab`), the same nine
  suites: 282 tests passed.
- Documentation: `validate_documentation.py` OK.

What these prove: the slot and edge-scroll rules (criteria 1 hold values, 3 and
4 as policy), and that the pinned sources and Help catalog agree with the
change. They do not prove the gesture: no test lifts a clip.

## Remaining gates

- Physical iPad: every acceptance criterion (checklist 2A, "LAYDRG1205
  in-place clip reorder"). The gesture has never run on a device or simulator.
- Release main-stack gate (`check_release_stack.sh`) on the tree that is
  uploaded: `ContentView` gained three closures and three functions.
- Full unit suite on the merged tree before upload (W1).
- Known limits to judge on the device: overview zoom lifts only the selected
  clip; after a drop that followed edge scrolling the playhead returns to its
  position at lift; the lifted copy is a tinted chip, not a thumbnail.
