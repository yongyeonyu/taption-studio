# SPKLAN1128: extra speaker badge under a one-line subtitle row

Owner 2026-11-28 (iPad screenshot, after a split and undo): the subtitle list
row "안녕하쇼" shows its "--" speaker badge and a second, clipped badge
under it. "화자 아이콘이 두번째 것이 나오는데 정렬해줘. 안나오게".

## Cause

The row's text and its speaker lane count lines differently.

- Text: `SubtitleLineDisplayPolicy.normalizedText` trims blank lines at both
  ends before it splits lines.
- Speaker lane: `currentSpeakerAssignments` uses
  `SubtitleMultilineTextPolicy.explicitLineCount(for: draftText)` on the
  untrimmed text.

So a text such as "안녕하쇼\n" shows one line but two badges. The row is one
line tall, so the second badge is clipped. The scrub transcript surface
(`SubtitleEditorPanelView`) builds its badges the same way.

Not proven: that this row's stored text really ends with a newline. The
screenshot fits that, and no other path gives two badges for one displayed
line, because the badges and the text read the same `draftText`.

## Solution

- `SubtitleEditorSpeakerLaneLayout.visibleExplicitLineIndexes(for:)` and
  `visibleAssignmentIndexes(for:assignmentCount:)` in
  `UX/Common/SpeakerPresentation.swift`. They return the raw line indexes
  that stay after the display trim.
- The row's speaker lane and the scrub transcript badges draw only those
  indexes.
- The indexes still address the untrimmed line assignments, so the picker
  writes to the right line. Stored text, speaker data and export are
  unchanged.

## Acceptance criteria

1. A row whose text ends (or starts) with blank lines shows one badge per
   displayed line.
2. Blank lines between text lines keep their badges, as before.
3. With a leading blank line, the visible lines keep their own speakers.

## Evidence

- `TaptionTests/UX/SubtitleSpeakerLaneVisibleLinesTests.swift` (new, 4
  tests). It calls the new policy, so it does not compile without this change.
- run1 (`run.sh run1`, own simulator SPKLAN1128-iPad, iPad Pro 13-inch (M5),
  iOS 27.0, Debug, build lock held): 3 suites, 49/49 passed, 0 failed, 0
  skipped (`run1.xcresult`). It includes the new suite and the existing
  `SubtitleRowTimeTagSpeakerPopupPolicyTests` (source pins on the speaker
  lane) and `SubtitleEditorPanelLayoutMetricsTests`.
- Version cut 00.03.72 (378) on owner request: `validate_version.sh` OK.
  Release note `docs/release_notes/RELEASE_v00.03.72.md`.
- iPad install (`device378/summary.md`): Debug 00.03.72 (378) built and
  installed over the app. The readback shows 00.03.72 / 378, the app
  launched, and the screenshot shows the project list. No data was written.

## Remaining gates

- iPad: the owner's repro row shows one badge.
- Not done: commit, push, upload.
