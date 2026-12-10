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

Simulator only (own simulator "EMOCNV1209-iPad", iPad Air 11-inch M4, iOS 27.0,
Debug, own DerivedData on a request-named work image, build lock held for every
run). Simulator evidence does not replace the iPad check.

| Run | What | Result (from the xcresult) |
|---|---|---|
| `focused1` | first attempt | no evidence: stopped while compiling dependencies with "No space left on device" although the image had 12 GB free; not reproduced |
| `focused2` | same selectors | build failed: `SubtitleStylePanelView+Speaker.swift` still named `StyleTab.decor`; fixed |
| `focused3` | 11 suites incl. `ContentViewModelTests`, `NLEClipStripTimelineLayoutTests`, `CustomFontLibraryStoreTests` | 1105 run, 1103 passed, 2 failed: (a) `EditorWidgetLayoutTests.phoneTopPlaybackTransportOwnsASeparateLaneAboveTouchWidget()` summed the panel without the new row, expectation updated; (b) `CustomFontLibraryStoreTests.storeImportsRegistersAndReloadsOTFFace()` requires a font fixture file that is not on this Mac (`fontFixtureURL`), unrelated to this change and left as is |
| `focused4` | `DecorEmoticonCanvasLayoutTests`, `EditorWidgetLayoutTests`, `DecorExportOverlayTests` | 70 run, 70 passed |
| `ui1`..`ui5` | `DecorEmoticonCanvasUITests` while it was being written | see "Open defect" |
| `final1` | 9 unit suites + `DecorEmoticonCanvasUITests/testAddAStickerFromTheEmoticonCanvasAndReturnToSubtitles` on the final source | 273 run, 273 passed, 0 skipped; all 14 `DecorEmoticonCanvasLayoutTests` and `theSubtitleStylePanelHasNoDecorationTab()` are in the log as passed |
| `mutant1` | negative control: lane rule and body-drag rule deliberately broken, source restored afterwards | failed as required: `barsUseTheGlobalCanvasTimeAxis()`, `aTouchPicksTheLaneUnderTheFinger()`, `draggingTheBodyMovesTheItemAndKeepsItsLength()` |
| `merge1` | after merging main (da1f2711b) | no evidence: the Mac went offline during the compile ("BUILD INTERRUPTED") |
| `merge2` | merged source: `DecorEmoticonCanvasLayoutTests`, `EditorWidgetLayoutTests`, `DecorExportOverlayTests`, `DecorHandwritingCanvasTests`, `DecorEmoticonCanvasUITests` | build succeeded; 72 run, 71 passed, 1 failed: the UI test's last step (a tap on the bar reopens the menu) did not open the menu within 10 s; load average was about 60 to 80 |
| `merge3` | the UI test alone, same source | 1 run, 1 passed |

The `merge2` UI failure was not reproduced and its cause is not known: one
failure and one pass on identical source, with `final1` passing before the
merge. Treat "tap a bar to reopen its menu" as a point to check on the iPad.

Merging main conflicted only in the generated `LanguageCatalog.json`; it was
regenerated with `build_localization.py write` from the merged sources and
`check` passes.

`ContentViewModelTests` (its decoration tests included) ran in `focused3` only;
the source changed after it only in `DecorEmoticonCanvasView.swift`
(accessibility modifier order) and the two test files.

Not run: the whole test plan, the Release stack gate, any physical device.

Screenshots (simulator, English test locale): `emoticon-canvas-row.png`,
`emoticon-canvas-add-menu.png`, `emoticon-canvas-edit-menu.png` beside this
file.

## Open defect

VoiceOver: a bar's accessibility element has the right label ("Text Sticker"),
value ("0:00 – 0:03"), button trait and select action, but XCUITest reports its
frame as the whole row (820 x 44) instead of the bar. Two attempts (accessibility
modifiers before the offset; an explicit container) did not change it, so the
focus rectangle is expected to cover the row. Touch is not affected: the UI
test selects the bar by tapping its drawn position.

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
