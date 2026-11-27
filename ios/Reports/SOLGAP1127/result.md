# SOLGAP1127 — whole-video "+" on a freshly loaded video

Owner 2026-11-27 (iPad screenshot, IMG_2157.MOV, 40.6 s, no captions):
"첫 영상 불러 왔을 때 자막 세그먼트 전체로 '+'해서 추가할 수 있게
자막에디터와 세그먼트에 반영".

## Cause

A video with no captions already has one silence gap over the whole timeline
(`SubtitleTimelineRows.projectedRows`, `includeTrailing: true`), and its "+"
already adds one caption over that span (`addSubtitleFromSilenceSegment`). But:

- Timeline: the gap's "+" and its 44 pt hit target are centred in the gap
  (`SubtitleFrameTrackView` silence targets, retained node text layer). A
  40 s gap at the default zoom is ~2000 pt wide, so the "+" sat at ~20 s, off
  screen at frame 0, and a tap elsewhere in the gap does not add.
- Editor: the "+" uses the inactive (faint) presentation until the row is
  selected, so it read as disabled.

## Solution

`Core/Engine/Policy/SoleSilenceRowAddPolicy.swift`: when the only row is a gap,

- the timeline "+" centre sits 56 pt after the gap's start (just right of the
  playhead at frame 0), in the lane hit target (`SubtitleFrameTrackView`), the
  retained layer (`TimelineSegmentSurfaceHostUIView+SegmentNode`, passed from
  `TimelineSegmentSurfaceHostView`) and the SwiftUI fallback
  (`SegmentTimelineBlockView`);
- both editor surfaces draw the "+" active without a selection
  (`SubtitleEditorRowComponents` via `SubtitleEditorRowView`, and
  `SubtitleEditorScrubTranscriptSurface` via the panel presentation).

Every other gap keeps its centred, selection-driven "+". The add itself is
unchanged.

## Acceptance

- Fresh video, no captions: editor row "+" is bright; timeline shows "+" just
  right of the playhead; either "+" adds one caption from 0 to the video end;
  Undo removes it.
- Projects with captions: gaps look and behave as before.

## Second cause found in testing (real root cause of the no-op "+")

`ContentViewModel.buildTimelineCache` dropped every timeline row when there
were no captions (`timelineSubtitles = correctedSubtitles.isEmpty ? [] : rows`).
So the lane had no gap block at all, and the editor's "+" was a no-op:
`convertSilenceSegmentToSubtitle` looks the gap up in `timelineSubtitles`.
Fix: keep `rows` for the timeline. With no media, the early return already
gives `[]`, so the home screen stays empty. The timeline frame index stays
empty without captions, so playback selection and boundaries are unchanged.
run4 showed that exposing the gap there made four playback-tick tests publish
`videoState`.

## Speaker popup entry (375 report)

The 375 speaker popup showed 타자 효과 only when the panel allowed content
editing, so normal mode showed speakers only. The entry now follows the popup
itself (`speakerPopupTypingEffectActions(isGap:)`).

## Evidence (simulator, iPad Pro 13-inch, iOS 27)

- run1: 40 suites pinning the changed files, 738 tests: only the new model test
  failed. That failure was the root cause above.
- run2: speaker-popup change, 4 suites, 53 tests.
- run6 (final tree): `SoleSilenceRowAddPolicyTests`, `A11yDSubtitleEditorTests`,
  `ContentViewModelTests`, timeline cache, drag and clip reorder suites. 979
  tests: 976 pass. The 3 failures are unrelated:
  - two Whisper menu cache tests, which also fail at HEAD (run5base);
  - `coldThousandCaptionBuildFitsOneFrameOnProMotionDevice`, a timing budget
    at load ~80 that passed in run4.

## Remaining gates

- iPad: fresh video with no captions. The lane shows the gap and its "+" right
  of the playhead; the editor "+" is bright; either "+" adds one caption over
  the whole video; Undo removes it.
- iPad: in normal mode the speaker popup lists 타자 효과.
