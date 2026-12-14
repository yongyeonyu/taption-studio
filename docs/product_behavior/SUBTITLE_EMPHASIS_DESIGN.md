# Subtitle emphasis design (ADR `EMPHDS1213`)

**Status:** Accepted 2026-12-13 (owner decisions recorded at the end). All
stages are in source (`EMPH1213S1`–`S6`, first in 00.03.83 (391)); the device
check is open (`ios/Reports/EMPHDV1213/result.md`).
**Date:** 2026-12-13
**Deciders:** 대표님
**Part of:** `FEAT-028` Phase 4 "Auto emphasis" in
[`EXTERNAL_AI_CONNECTION_DESIGN.md`](EXTERNAL_AI_CONNECTION_DESIGN.md)
("Differences from the directive" item 8).

## Context

Auto emphasis was specified as "SRT only: bold, italic, underline and
`<font color>`; no size or typeface change". The app cannot hold that today.
Read from source at `aa6fde735`:

- `SubtitleSegment` has text, timing, speaker, per-line speaker assignments and
  per-line avatar performances. It has no inline style.
- `SRTSpeakerColorCodec` gives `<font color>` one meaning: the speaker of a
  whole line. Export wraps each line in its speaker colour when
  `SRTSpeakerColorMode.speakerColorTags` is on. Import reads the colour
  of a whole-line wrapper as a speaker and then strips every font tag.
- No code reads or writes `<b>`, `<i>` or `<u>`. Import keeps them as literal
  text in the caption (corrected 2026-12-13: an earlier draft said import
  drops them). Stage 6 (`EMPH1213S6`, 2026-12-13) now reads them back as
  emphasis.
- The project's `settings.json` key set is the format kit's contract with the
  sibling app, so a new feature does not add keys there. The jamo typing
  effect (`JAM1125A01`) already solved this with its own generation blob,
  `subtitle-typing-effect.json`, written only when used and pruned at save.

So emphasis needs its own data, separate from speaker colour. It must also
never change the caption text, timing or ids, which are what the user shot
and said (product invariant).

## Decision (proposed)

1. **Separate presentation layer, like the typing effect.** A new value
   `SubtitleEmphasis` holds, per caption id, a list of spans. Caption text,
   timing, ids and speaker data never change. A project without emphasis has
   no blob and behaves exactly as today.
2. **A span is anchored to text, not offsets.** A span stores the line index,
   the emphasised phrase, which occurrence of that phrase in the line, and
   the style. When an edit removes the phrase, the span is dropped at save
   (as stale typing-effect ids are). Offsets would silently shift onto the
   wrong word after any edit earlier in the line; an anchor either still
   matches or is visibly gone.
3. **Styles:** bold, italic, underline, and colour from a fixed emphasis
   palette that shares no colour with the speaker palette. No size or
   typeface change.
4. **Persistence:** its own blob `subtitle-emphasis.json` with a role in
   `FinalierProjectPaths`, written through `FinalierProjectStore` like
   `subtitleTypingEffectRole`. Same project files on iPad and iPhone.
5. **Undo:** one emphasis change (accepting an AI proposal, removing a span)
   is one `SubtitleEditHistory` step with before/after snapshots, following
   the canvas-settings and typing-effect pattern.
6. **SRT export:** the user's SRT export writes `<b>`, `<i>`, `<u>` and inner
   `<font color>` around the phrase. The project's own SRT, autosave and
   backups stay plain, so the round trip and speaker import do not change.
   With speaker colour tags on, colour emphasis is still sent as colour: an
   inner `<font color>` inside the line's speaker `<font>` (owner decision 1).
   Speaker import keeps reading the outer wrapper only.
7. **AI task:** `ExternalAIEmphasisTask` on the shared proposal engine. It
   sends row text only and returns `{n, phrase, style}`. The validator keeps
   a proposal only when the phrase occurs in that line, at most two spans per
   line, and no span overlaps another. Accepting writes spans through the
   emphasis owner (one Undo). Nothing else in the document changes.
8. **Owners** (to be registered in `FEATURE_BOUNDARIES.md` before code):
   - value and SRT tag writer: `Core/Common/Emphasis/SubtitleEmphasis.swift`;
   - persistence: `FinalierProjectStore` plus a `FinalierProjectPaths` role;
   - model bridge and Undo: `UI/Release/ContentViewModel+SubtitleEmphasis.swift`;
   - AI task, transport extension and session under `ExternalAI/` like the
     other Phase 4 tasks.
   `SRTSpeakerColorCodec` keeps its meaning. The emphasis writer composes
   with its output; it does not reinterpret `<font color>`.

## Options considered

| Option | Complexity | Data risk | Notes |
|---|---|---|---|
| A. Sidecar layer, text anchors (chosen) | Medium | Low: text never changes | Matches the typing-effect pattern; no format-kit key change |
| B. Store tags inside `SubtitleSegment.text` | Low | High | Tags leak into search, STT learning, translation and the AI requests; text no longer equals what was said |
| C. New fields on `SubtitleSegment` | Medium | Medium | Touches the shared project contract with the sibling app and every segment copy path |
| D. Character offsets instead of anchors | Medium | Medium | Silently moves emphasis onto the wrong word after an edit |

## Consequences

- Easier: emphasis can be removed as a whole without touching text; the AI
  never sees or edits tags; old projects and the sibling app are unaffected.
- Harder: every export that should show emphasis must ask the emphasis owner
  (as exports ask the typing-effect owner today).
- Harder too: the player preview and the burned-in video must draw styled
  runs (owner decision 2), so the renderer draws attributed runs per line.
- Done in stage 6 (`EMPH1213S6`): SRT import keeps `<b>/<i>/<u>` and emphasis
  colour tags as spans.

## Stages

Data model and save/reopen first, export second, AI third (repository rule).

1. `SubtitleEmphasis` value, anchor matching, blob save/reopen and pruning,
   Undo. Tests: round trip, stale anchor pruned, text never changes.
2. SRT export writer, with and without speaker colour tags. Tests: exact
   output for each style and for the collision rule.
3. `ExternalAIEmphasisTask`, request, validator, session and AI tab section
   (DEBUG preview, like the other Phase 4 tasks).
4. Player preview and burned-in video draw the spans (owner decision 2).
5. Manual editing: select words in the editor, choose a style; remove from
   the row menu (owner decision 3).
6. Optional: SRT import keeps `<b>/<i>/<u>` as spans.

## Owner decisions (2026-12-13)

1. Colour emphasis with speaker colour tags on: **send it as colour**, an
   inner `<font color>` inside the speaker colour. Some players show only one
   colour; that is accepted.
2. Visible in **SRT export, the player preview and the burned-in video.**
3. Made by **AI proposals, removing from the row menu, and manual selection**
   in the editor.
