# TYPEFX1128: typing effect shows no timeline mark

Owner 2026-11-28, on 00.03.72 (378) on the iPad: "타자효과 눌러도 자막
세그먼트 표시도 안되고 적용도 안된다".

## Observation

`latest.jsonl`, the app's automation log, was copied read-only from the iPad.
At 04:34:49Z, 04:35:03Z and 04:35:17Z it shows the same sequence each time:

1. The speaker popup opens.
2. The typing-effect settings menu opens through the dismissal hand-off
   (`waiting_for_menu_dismissal` → `presented`).
3. The owner touches the card at the bottom left, where the unanchored card
   sits: (193, 880), (176, 756), (165, 773).
4. The menu dismisses.

So the menu opened and a menu command was chosen each time. The log has no
event for a typing-effect change, so it does not show which command was
chosen.

## Cause

The subtitle timeline lane draws in a retained UIKit page
(`TimelineContentTranslationView` → `TimelineRetainedContentRoot`). That page
does not inherit SwiftUI's environment. Only seven values are forwarded by
hand: localization, settings, scale, color scheme, locale, direction and type
size.

- `subtitleTypingEffect` was not forwarded. `SegmentTimelineBlockView` read
  the default value, which is empty, so the typewriter badge never showed.
- The page is re-hosted only when its materialization identity changes. The
  subtitle lane passed no content invalidation ID, so turning the effect on
  or off would not have refreshed the page either.

The code paths were read end to end, from the settings menu to the row to the
canvas to `ContentViewModel.setSubtitleTypingEffect`. Nothing in them breaks
the command itself.

"적용도 안된다" (preview): the preview stays plain by the owner's choice in 375
(`JAM1125A01` stage 4). The effect applies only to export: cumulative SRT and
burned-in video. The owner should be told this again.

## Solution

- `TimelineRetainedContentHost.swift`: the translation host reads
  `subtitleTypingEffect`, and the root forwards it to the hosted page.
- `SubtitleTypingEffectTimelineBadgeMetrics.retainedContentInvalidationID(_:)`
  returns the enabled line IDs. Speed is left out because it does not change
  the badge.
- `SubtitleFrameTrackView.swift` passes that ID as the lane's
  `contentInvalidationID`.

## Acceptance criteria

1. Turning the effect on or off changes the subtitle lane's materialization
   identity. A speed change does not.
2. On the iPad: after 타자 효과 넣기, the segment shows the typewriter icon and
   the row text turns green. After 빼기, both go away.

## Evidence

- `TaptionTests/UX/SubtitleTypingEffectTimelineRefreshTests.swift` (new, 2
  tests). It calls the new ID function, so it does not compile without this
  change.
- run1 (`run.sh run1`, simulator SPKLAN1128-iPad, iOS 27.0, Debug, build
  lock held): exit 0, nothing failed. All 18 requested suites appear in the
  log:
  - Swift Testing: 350 tests in 16 suites passed. The log names
    `SubtitleSegmentInteractionContractTests` by its `@Suite` title,
    "Protected subtitle segment interaction".
  - XCTest: 128 tests passed (`TimelineRenderSpineTests`,
    `TimelineWaveformPresentUntilReplacedContractTests`).
  - The run includes both new tests and every suite that pins
    `TimelineRetainedContentHost.swift` or `SubtitleFrameTrackView.swift`.

## Second round (owner 2026-11-28, after the first reinstall)

- Icon still missing: on the owner's line (04:16-29:57) the icon sat at the
  block's own start, which was off screen. It now follows the visible left
  edge of the block (`leadingOffset`), and settles there at rest.
- Green text only after another action, on some rows: the editor's UIKit
  transcript surface rebuilds rows only when its layout key changes, and per
  row only when the reuse token changes. Neither key included the typing
  effect. Both now carry it (`typingEffectLineIDs`, `hasTypingEffect`).
- Preview: per the owner's words, the preview again shows the typing state
  per frame. This reverts the 375 "preview stays plain" choice.
- Menu, as the owner asked: on a line that already has the effect, the four
  speeds are one stepped slider, committed once on release (one Undo
  step). 빼기 sits bottom-left and 취소 bottom-right.
- The log now records `subtitle_typing_effect_command` for each add or
  remove.
- run5: Swift Testing 672 tests in 34 suites and XCTest 131, all passed. It
  includes 5 new tests and the 6 typing-effect view model selectors (exact
  `()`). run3 never ran, because unquoted `()` broke the shell; run4 failed
  to compile the slider. Both were fixed.
- Reinstalled on the iPad (`device378b/summary.md`). The launch screenshot
  shows the icon at the left edge.

## Third round (owner 2026-11-28: "왼쪽 상단 아이콘이 안 나옴")

- Seen in the owner's screen at 17 % zoom: no icon pixels anywhere in the
  lane (color scan), and none covered. At 64 % the icon was present.
- Cause: when `allowsTimelineEditing` is false (below the editing zoom), the
  partition gives the lane no interactive block views. Fills and text then
  come from the vector scene, and the badge lived only in
  `SegmentTimelineBlockView`.
- Fix: `SubtitleTypingEffectTimelineBadgeLayer` in the lane draws the badge
  for each visible line with the effect that has no block view
  (`blocksWithoutView`). The badge sits at the block's top-left, or at its
  visible left edge. Lines with block views keep their own badge, so it
  still moves with a dragged block.
- run6: Swift Testing 673 tests in 34 suites plus XCTest 131 passed, including
  the new `linesWithoutABlockViewGetTheirBadgeFromTheLayer()`.
- Reinstalled (`device378c/summary.md`).

## Remaining gates

- Owner confirmed on the iPad (2026-11-28): the badge also shows when zoomed out ("나옴").

- Installed: Debug 00.03.72 (378) rebuilt with all fixes and installed over
  the app on the iPad. Readback and launch OK (`device378b/summary.md`).
- Closed 2026-11-28: the owner checked it on the iPad and reported "다 잘 됨".
  The check covered instant green, the timeline icon, preview typing, and
  the slider menu.
- Committed and pushed on the owner's request (2026-11-28).
