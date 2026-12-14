# Subtitle handwriting effect (design, not built)

Owner 2026-12-13: "손글씨 효과도 키보드 효과처럼 나오게 해줘. 공들여서
만들어야 함", answered "A, B 둘 다". A, the writing effect of a handwriting
sticker, shipped in source with `HWFX1213`
(`ios/Reports/HWDONE1213/result.md`). This record is B: a caption's words
appear as if written by a pen, the way the typing effect (`JAM1125A01`,
`TYPEFX1128`) makes them appear key by key.

## What the user sees

- The same entry points as the typing effect: the row's double-tap menu, the
  speaker popup and VoiceOver offer 손글씨 효과 넣기/빼기; the timeline
  segment shows a pen icon above its left handle; a tap opens the same popup
  with the four speeds (느리게, 보통, 빠르게, 아주 빠르게) on one slider.
- A caption has one effect at a time: turning on handwriting turns off typing
  and the reverse.
- Each letter is traced along its outline in reading order, then filled; a
  pen tip rides the trace. Hangul is drawn syllable by syllable, Latin letter
  by letter. Spaces and punctuation follow at the pen's pace.
- Timing never moves: the caption's start and end frames stay as they are,
  and the last letter is complete no later than the caption's end (the speed
  is shortened to fit, as the typing effect does).

## How it is drawn

- Glyph outlines come from the caption's own font through Core Text
  (`CTFontCreatePathForGlyph`), so every style, size and stroke of the caption
  is kept. No stroke-order data set is needed, so there is no licence to clear.
- Progress per frame is a pure function of the caption's frames, the speed
  and the text, in `TaptionSubtitlePolicy` beside `JamoTypingEffect`, so
  preview, burned-in export and both apps use the same frames.
- Export: burned-in video draws the trace; SRT and FCPXML carry the plain
  text, as with the typing effect.

## Decisions for the owner

| # | Question | Recommendation |
|---|---|---|
| B1 | Show the effect in the editor preview as well as export (as the typing effect does since 378), or only in export? | Preview too: a trace is hard to judge without seeing it |
| B2 | Outline trace (any font, no data) or real stroke order (needs a licensed Hangul stroke data set)? | Outline trace now; stroke order only if the trace does not look written |
| B3 | Free or Pro? | Same tier as the typing effect |

## Not decided here

The pen sound, a per-caption speed (the typing effect has one speed per
project), and iPhone layout of the popup.
