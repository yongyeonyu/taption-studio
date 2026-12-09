# EMOCNV1209 — Emoticon Canvas (multi-layer timeline, stage 1)

Owner decision 2026-12-09: a new row named "Emoticon Canvas" (이모티콘 캔버스)
directly under the global canvas shows stickers, speech bubbles and handwriting
as bars; its property is "image layer, text editing kept"; the Decoration tab
leaves the subtitle style panel.

## Cause

Decoration (`FEAT-034`) could only be reached through a tab of the subtitle
style panel, and nothing on the timeline showed when a sticker is on screen.

## Solution

- `Features/Decor/DecorEmoticonCanvasLayout.swift` (new, pure rules): lane per
  item (first free lane, overlapping items never share one, at most 4 drawn),
  bar rectangle on the global canvas's frame-to-x mapping
  (`SubtitleGlobalCanvasFrameGeometry.unitPosition`), kind (text, speech
  bubble, image, handwriting, shape) with a symbol and a brightness each,
  touch hit (a thin bar is reached like a 44 pt target), drag result
  (body moves and keeps length, an end trims, locked and attached items stay).
  Time, lock and attachment are read from the kit's `DecorLayerBar`.
- `Features/Decor/DecorEmoticonCanvasView.swift` (new): the row
  (`DecorEmoticonCanvasView`) and the panel shown in the subtitle editor's
  place (`DecorEditorPanelOverlay`, back button returns to the subtitle list).
  A drag calls `decor.preview` every input frame and commits once on release
  through the existing `update` closure (one Undo step).
- `DecorCoordinator`: `isAddMenuPresented`, `editorPanel`, `closeEditorPanel()`;
  selecting an item closes the add menu. The new published property is in
  `publishedKeyPathsForPrewarm()`. Nothing was added to `ContentViewModel`.
- `DecorTabView` now renders either the add menu or the selected item's menu
  (same controls as before).
- `SubtitleSegmentsPanelLayoutMetrics.emoticonCanvasHeight`: 44 pt taken from
  the touch widget when the touch widget keeps at least 120 pt, else 0. Every
  consumer of the metrics (transport lift, track geometry) sees the same
  number. `SubtitleSegmentsPanelView` places the row under the global canvas.
- `SubtitleStylePanelView`: the Decoration tab, its parameter and `StyleTab.decor`
  are removed. A stored "decor" tab falls back to the default tab.
- Copy: seven catalog entries (`Language/screens/subtitle_style.json`, English
  source, authored Korean), resources regenerated.

## Included / not included

- Included: items 1 to 5 of the request, and item 6 (body drag to move, end
  drag to trim, preview every input frame, one commit on release).
- Limits of item 6: the row shows the whole video, like the global canvas, so
  one point is many frames on a long video; a bar narrower than 44 pt can only
  be moved, not trimmed. No snapping.
- Not included: photo/GIF import (out of scope); a playhead line on the row;
  the row on screens where the touch widget would fall under 120 pt and in the
  landscape keyboard editing stack (`timelineStackOnly`). On those screens
  there is no entry point for adding a sticker in this change.
- The add button overlays the last 44 pt of the row, so a bar that lies wholly
  under it is selected on the video instead.

## Acceptance criteria

1. A row is visible under the global canvas; bars start and end at the same x
   as a subtitle bar with the same frames above.
2. Overlapping items are in different lanes; kinds differ without color.
3. A tap selects the item and opens its menu in the subtitle editor's place;
   the back button returns to the subtitle list.
4. The add button opens the add menu there; a new item lands at the playhead,
   selected.
5. The subtitle style panel has no Decoration tab.
6. A drag previews every frame and commits one Undo step.

## Evidence

See "Runs" below. Source and documentation checks:

- `python3 ios/Scripts/build_localization.py check`: catalog and generated
  resources match.
- `python3 ios/Scripts/validate_documentation.py`: Documentation OK.

## Runs

(filled in by the run that produced this report; see the PR description for
the state at push time)

## Overlap with `claude/project-thread-qyhowe`

Only `docs/help_backlog.md` (this change appends a section at the end; that
branch edits lines inside the kaomoji section). No shared Swift file:
that branch edits `DecorHandwriting.swift`, which this change does not touch
(`DecorHandwriting.swift` still reads `DecorTabView.colorChoices`, kept).

## Remaining gates

- iPad physical check: `docs/planning_queue/ACTION_ITEMS.md` section 2A,
  "FEAT-034 Emoticon Canvas".
- Release stack gate (`check_release_stack.sh`) not run.
- Software keyboard behavior of the sticker text field inside the editor area
  is unverified.
