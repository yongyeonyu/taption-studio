# EMOSEG1213 — Emoticon segment row under the subtitles, emoticon lane inside the global canvas box

Owner request 2026-12-13: "이모티콘 캔버스가 글로벌 캔버스에 흰색 박스 안에 포함이
안되는데 포함되게. 그리고 자막 세그먼트 아래에 이모티콘 세그먼트가 1개 추가되고,
이모티콘 세그먼트는 겹치게 배치 가능하게." Follow-ups the same evening:
"이모티콘은 자막과 별개이고 이거 파이널컷이나 루마퓨전과도 연결할 수 있게 해줘",
"fcpxml 양식 공부해서 어떻게 적용할 수 있는지 조사", "루마퓨전에도 적용되야 함".

Owner answers (multiple choice, 2026-12-13):
- Where: both — a new emoticon row directly under the zoomed subtitle
  segments, and an emoticon lane inside the global canvas box; the 44 pt row
  outside the box is removed.
- Overlap: stacked in the one row, the later/front item on top.

Worktree `/Volumes/TaptionScratch2/EMOSEG1213/wt`, branch `claude/emoseg1213`
from `origin/main` a4f85d17d. Kit: a clean export of `finalier-kit` bbd4cde
(the shared kit checkout has another session's uncommitted files).
Nothing committed or pushed.

## Cause

- The EMOCNV1209 row was a separate 44 pt view under `SubtitleGlobalCanvasView`
  with its own background and no border, so it read as outside the global
  canvas's box.
- That row used the global canvas's whole-video axis and put overlapping
  items in separate lanes (up to 4), which the owner did not want.
- There was no emoticon row on the zoomed timeline.

## Solution

- `Features/Decor/DecorEmoticonCanvasLayout.swift`: lanes removed. Every bar
  spans the one row; `drawOrder` = smaller `layer` behind, then document
  order, the selected item last (front); `hit` returns the front-most bar under
  the finger. Bars can be laid out on any frame-to-x mapping; a drag on the
  zoomed row converts points with the row's points-per-frame.
- `Features/Decor/DecorEmoticonSegmentRowView.swift` (new): the row under the
  subtitle segments, drawn through the same `TimelineViewportCanvas` the
  subtitle and waveform lanes use (shared zoom, viewport and playback clock),
  bars at `layout.contentX(frame:)`. Its retained page identity carries the
  bars' times, selection and editability, so a drag preview re-hosts the page
  every input frame. Only bars take one-finger touches; two fingers zoom.
  The add button sits at the row's trailing end.
- `Features/Decor/DecorEmoticonCanvasView.swift`: now the bars of that row
  (hit shape = bars only), the add button and the read-only overview lane
  (`DecorEmoticonOverviewLaneView`, Canvas) are separate views.
- `VideoTimelinePanels.swift`: order is subtitle segments → emoticon row →
  spacing → global canvas box (global canvas `globalCanvasBoxHeight` tall,
  with `emoticonLaneHeight`).
- `SubtitleGlobalCanvasView.swift` (`emoticonLaneHeight`): after the first
  screenshot showed the lane under the white visible-window box, the lane
  became part of the global canvas itself. The marker, silence and subtitle
  lanes draw above it; the background, outer border, white visible-window box,
  playhead and scrub cover the whole box, lane included (lane capped at a
  third of the box). Marker taps keep the upper lanes' size.
- `Core/Engine/Presentation/TimelineLiveSurfacePresentationPolicy.swift`
  (timeline core, one line): `emoticon_segment_row` joins
  `gpuResidentBaseSurfaceRoles`. Without it the row moves one view-update late
  behind the subtitle lane (caught by
  `TimelineWaveformLaneSharedProjectionTests`). It has no vector replacement,
  so a pinch scales its page with the timeline, like the waveform.
- `TimelinePanelInteractionSupport.swift`: `emoticonOverviewLaneHeight` (10 pt)
  next to `emoticonCanvasHeight` (44 pt); both come from the touch widget only
  when it keeps 120 pt. `globalCanvasBoxHeight`; `keyboardLiftVisibleHeight`
  now includes the row and the lane.
- Decoration stays separate from subtitles: nothing here reads or writes
  subtitle state.
- Export research: `docs/product_behavior/EMOTICON_INTERCHANGE_DESIGN.md`
  (design record, not implemented, three owner decisions).

## Acceptance criteria

1. The emoticon row sits directly under the subtitle segments; a bar starts
   and ends at the x of a subtitle block with the same frames, at every zoom.
2. Overlapping emoticons share the row; the front one is drawn last and takes
   the touch.
3. The global canvas box, and its white visible-window box, contain the
   emoticon lane.
4. Tap selects, body drag moves, end drag trims, one Undo per drag; add button
   works.
5. Panel heights still add up to the panel height.

## Evidence

Simulator only: `EMOCNV1209-iPad` (iPad Air 11-inch M4, iOS 27.0), reused because
that run is finished and it saves internal disk. Debug build, DerivedData
`/Volumes/TaptionScratch2/EMOSEG1213/dd`, build lock held for every run
(`/Volumes/TaptionScratch2/EMOSEG1213/run_tests.sh`). Simulator evidence does
not replace the iPad check.

- `unit5`: `DecorEmoticonCanvasLayoutTests`, `EditorWidgetLayoutTests`,
  `DecorReviewFixesTests` — 72/72 passed (xcresult counts). New:
  `overlappingItemsShareTheOneRowAtFullHeight()`, `theFrontItemIsDrawnLast()`,
  `aTouchOnOverlappingBarsPicksTheFrontOne()`,
  `zoomedRowBarsFollowTheZoomedTimelineMapping()`,
  `onlyTheBarsTakeTouchesInTheRow()`,
  `theWhiteVisibleWindowBoxCoversTheEmoticonLane()`; updated metric tests.
- Negative proof `neg1` (one-row stacking, front order and the box lane
  disabled: document order, two lanes, lane height 0):
  `DecorEmoticonCanvasLayoutTests` failed, 6 tests, 12 issues, exactly on the
  new rules; the real code was restored afterwards (no marker left).
- `reg3`: 17 suites (the 12 that read the changed files' source, global
  canvas suites, the three above) — 350/350 passed. `reg1` before the role fix
  had 2 failures in `TimelineWaveformLaneSharedProjectionTests` (the new role
  was not in the retained set); fixed, `reg2` 33/33.
- `ui3`: `DecorEmoticonCanvasUITests/testAddAStickerFromTheEmoticonCanvasAndReturnToSubtitles`
  1/1 passed: the row sits under the subtitle lane and above the global
  canvas; the lane sentinel is inside the bottom half of the global canvas;
  add, select (tap on the bar), back and delete work.
- Screenshots: `emoticon-row-final.png`, `timeline-crop-final.png` (row with the
  new text sticker "Aa" from 0 to 3 s under the subtitle lane; the yellow bar
  in the global canvas's emoticon lane is inside the white visible-window
  box), `emoticon-edit-menu-final.png`.
- `python3 ios/Scripts/validate_documentation.py`: Documentation OK.

## Changed paths

`ios/Taption/UI/Release/Features/Decor/DecorEmoticonCanvasLayout.swift`,
`.../Decor/DecorEmoticonCanvasView.swift`,
`.../Decor/DecorEmoticonSegmentRowView.swift` (new),
`ios/Taption/UI/Release/VideoTimelinePanels.swift`,
`ios/Taption/UI/Release/TimelinePanelInteractionSupport.swift`,
`ios/Taption/UI/Release/SubtitleGlobalCanvasView.swift`,
`ios/Taption/Core/Engine/Presentation/TimelineLiveSurfacePresentationPolicy.swift`,
`ios/TaptionTests/UI/DecorEmoticonCanvasLayoutTests.swift`,
`ios/TaptionTests/UX/EditorWidgetLayoutTests.swift`,
`ios/TaptionUITests/DecorEmoticonCanvasUITests.swift`,
`docs/product_behavior/EMOTICON_INTERCHANGE_DESIGN.md` (new),
`docs/product_behavior/TEXT_STICKER_DECOR_DESIGN.md`,
`docs/project_reference/FEATURE_BOUNDARIES.md`,
`docs/planning_queue/ACTION_ITEMS.md`.

## Remaining gates

- Physical iPad: row moves with playback, scrub, pinch without lag; drag feel.
- The playhead line stops at the subtitle body and does not cross the
  emoticon row (owner of the playhead bridge is timeline core; not changed).
- Final Cut export of emoticons: owner decided 1-1 and 2-1 (design record);
  proposed as its own session. LumaFusion: later, needs the owner's sample
  archive (3-1).
- One-finger touches on the empty part of the row do nothing (pan stays on
  the other lanes); two fingers zoom.
- The transparent subtitle video does not draw decoration (pre-existing).
