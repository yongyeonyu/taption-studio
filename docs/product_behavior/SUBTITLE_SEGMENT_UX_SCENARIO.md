# Subtitle segment UX contract

This document defines the current subtitle-segment interaction contract. Do not
change the established normal-mode editor UI unless the owner explicitly asks.
An explicit current owner request may change edit-mode behavior.
`KEYBOARD_INPUT_SCENES.md` is authoritative for text-edit entry and exit.

## Interaction model

1. A single tap selects a subtitle segment.
2. Every real subtitle segment is an independent drag-and-drop item. Holding
   its body or either boundary arrow for `0.4 s` lifts that complete item into
   Reorder mode.
3. A boundary arrow begins in Trim mode. Moving beyond the `18 pt`
   pre-activation allowance before `0.4 s` keeps that gesture in Trim;
   continuing to hold inside the allowance promotes it to Reorder.
4. A selection sweep selects multiple segments and exposes one horizontal
   `Merge | Overwrite | Delete` menu.
5. Multi-selected blocks move directly by drag; there is no separate Move
   button.
6. An outside tap clears the applicable popup, proposal or selection state.
7. Text editing starts and ends only through `KEYBOARD_INPUT_SCENES.md`.

Reorder preserves the dragged segment's duration and identity. As its insertion
slot changes, every crossed segment shifts immediately into the vacated slot;
release commits the displayed order once. Trim changes only the selected
boundary. Selection, Reorder, Trim and popup handling are mutually exclusive,
with priority `Popup > Trim > Reorder > Select`.

## Gesture limits

`PackagedSubtitleSegmentLongPressPolicy` owns the public values below;
`SubtitleSegmentLongPressMergeGesturePolicy` is its app forwarding seam:

- activation duration `0.4 s`;
- maximum pre-activation travel `18 pt`;
- minimum horizontal move translation `24 pt`.

Other surfaces may use different long-press durations. Do not unify them
without an explicit product decision.

During a gesture:

- duplicate input for the same exact frame is ignored;
- multi-touch cooldown blocks accidental text-edit entry;
- a held drag cannot trigger double-tap editing;
- popups and Voice panels limit conflicting timeline gestures;
- every delivered input frame updates the visible transient state immediately
  and preserves the full-surface synchronization contract;
- release flushes the terminal input sample synchronously, and that preview
  remains visible until the committed model revision is presented;
- input-to-visible presentation never waits for a later drag, tap, timer,
  document save or diagnostic flush;
- document, undo and save state commit exactly once on release.
- returning a moved real or silence item to its original range publishes that
  original geometry while the finger is still down. Its release, a `.none`
  move, self-snap or same-frame release preserves the current index, ordering
  and every frame range as a complete no-op; it must not publish a replacement
  subtitle document, undo entry or save request.
- releasing a body Reorder removes its move-mode chrome in the release
  callback. The row then uses only the normal playhead-contained highlight;
  otherwise it returns to normal styling.
- system interruption or app deactivation cancels the body Reorder in the
  same callback, restores canonical geometry and creates no document, undo or
  save mutation.
- while a body Reorder finger with real horizontal movement is at or inside the
  left `0...20%` or right `80...100%` band of the currently visible viewport,
  the viewport scrolls continuously at a fixed `360 pt/s` toward that edge.
  Holding without movement never starts the clock. Leaving the band, releasing
  or cancelling stops the clock immediately.
  A lifted clip body follows the same hold, band and speed values
  (`NLEClipInPlaceReorderPolicy`, `TIMELINE_LAYERS_DESIGN.md` stage 1).

The immediate visible state includes the complete subtitle block: fill and
border, subtitle text, arrows, attached diamonds and guide lines, snap/merge
styling, and every segment whose frame range changes. These surfaces use the
retained live-delta path and share the input callback budget owned by
`EDITOR_INPUT_CALLBACK_VISIBILITY.md`. A full document/static-surface rebuild
per sample is forbidden.

Normal mode and text-edit mode use this same transient presentation, handle,
arrow, diamond and commit path. Edit mode may add text focus, but it must not
fork or weaken any subtitle-segment behavior.

## Subtitle split confirmation

The split popup owns an independent text cursor and timeline split frame.
Moving the text cursor changes only the text partition. Confirmation creates
exactly two contiguous ranges at the requested frame. Each real-text half
retains its 0.1-second minimum, while a blank silence half can be one project
frame long. Both preview and confirmation clamp to these same per-side limits.
A blank text half remains silence;
it must not insert placeholder text, a third row or proportional time ranges.
Preview and commit expose the same boundary and silence state. When the right
half is silence, keep the remaining real subtitle selected. Confirmation is
one document/Undo transaction; cancellation does not modify the document.

## Protected interaction owner and visual contract

`TaptionCoreEngine/SubtitleEditing/` owns the public UI-free subtitle behavior:
gesture thresholds and promotion, snapping and ripple calculations,
silence-inclusive insertion/repacking, return-to-source publication,
frame-only trim/split/merge, overwrite-sweep state and revision, shared-seam
ownership, operation lifecycle obligations, outside-dismiss state and
palette-free highlight roles. `Core/Engine` converts app models;
`ios/Taption/UX/Release/SubtitleSegmentInteraction/` retains app proposal,
session, live-delta, commit-plan and visual adapters. UIKit/SwiftUI adapters
collect input and apply document, Undo and save side effects. External surfaces
use only the lifecycle
`begin -> update(frame) -> end -> confirm/cancel`, and the document owner
applies one completed commit plan. Renderers must not reimplement opacity,
dash pattern, z-order, shared-seam ownership or overwrite-target decisions.

The visual stack is fixed from back to front:

1. normal subtitle;
2. original-position ghost;
3. moving subtitle;
4. red dashed boundary guides;
5. diamonds and active arrows.

Independent Reorder hides the stale canonical pixels for the moving subtitle
or silence segment and every crossed real or silence segment whose frame range
changes. It then shows exactly one `100%`-opaque live replacement per changed
item. Only the item under the finger uses the resolved theme's near-black move
fill and solid destructive-red outline, with near-white move ink for every
subtitle line or the silence segment's existing `+`; it also keeps both
theme-authored move arrows. Every crossed item keeps its existing styling at
its new geometry. Old-position bodies, duplicate text, secondary outlines on
the moving item and extended boundary guide lines are absent. Every crossed
item moves to its new slot in the same input callback.
Cancelling removes the live replacements and restores the complete canonical
A/B/C order in that callback; release
publishes the final delta, commits once and exposes the committed order before
the release callback returns. Boundary operations may show the original
boundary at `30%` opacity or as a red dashed guide. Diamonds and active arrows
are retained top-level chrome rather than segment children. Both diamonds for
the selected subtitle are recalculated on every live delta.

Two attached subtitles share one seam. The selected subtitle owns it when
applicable; otherwise the earlier subtitle owns it. The seam is drawn and hit
tested once, so adjacent blocks never create a doubled boundary. Moving its
diamond changes only the shared boundary; the two outer boundaries stay fixed.
A detached diamond changes only the selected subtitle's corresponding edge.

An interval without a caption can still contain audio. The editor treats
computed gaps, stored silence segments and committed empty cues alike.
Opening a legacy project preserves the original row IDs, bounds and wire flags.
Video-only projects derive the empty lane from the media duration.

Tapping `+` starts a draft. The first committed visible text creates a cue.
Leaving the draft empty adds no undo step. Clearing a cue takes effect when
the input session commits, preserving its bounds. Recognition placeholders
belong to the running job until it finishes.

Deleting an isolated gap extends the preceding caption to the next start or
the end of the lane. At the beginning it extends the first caption back to
zero. An empty track has no caption to extend. Deleting a split gap joins
only the adjacent seam. These operations preserve clip and audio timing.

A `0.4 s` body or boundary-arrow hold begins the same fixed-duration Reorder as
a real subtitle.
When the playhead is inside a silence segment, that segment keeps its silence
fill and `+` while its outline uses the exact active real-subtitle outline
color. Reorder release or cancellation restores this highlight only when the
playhead remains inside; otherwise the segment returns to normal styling.
Leading and trailing silence participate too. Reorder preserves each UUID and
frame duration, never merges adjacent silence segments, never opens an
overwrite proposal and persists the resulting silence order in the native
project frame sidecar. SRT contains only real cues at their resulting times.

A silence segment exposes both boundary arrows. Its outer leading edge is fixed
at frame zero and its outer trailing edge is fixed at the video end. Moving an
internal left edge ripples the complete earlier row set; moving an internal
right edge ripples the complete later row set. Every real subtitle duration is
preserved. A shared seam between adjacent silence segments redistributes their
durations without changing their combined span or UUIDs. Reducing one silence
segment to zero frames deletes it in the same release transaction, and one Undo
restores it.

## Boundary arrows

Arrow visibility is determined by segment width, selection and neighboring
geometry, not zoom duration.

- When both arrows fit, they appear inside the segment.
- When they do not fit, a selected segment may place them outside the block.
- A narrow unselected segment may hide them.
- Neighbor-facing arrows yield when the required seam gap is unavailable.
- A selected segment is exempt from neighbor-hiding rules.
- The sorted visible block set is resolved in one linear pass.
- During Trim, the dragged edge has exactly one arrow owner at its live frame;
  its canonical/source-position arrow and hit target are absent. The unchanged
  opposite edge may keep its canonical arrow.
- During whole-segment Reorder, both arrows belong only to the live moving
  segment. Cancel restores the canonical pair immediately, while release keeps
  only the committed-position pair.

Painting is separate from visibility (owner 2026-12-05, `SEGPRO1205`): the
handle is drawn only on the highlighted segment (selected, or under the
playhead) and on the live moving or trimmed segment. An idle segment keeps its
arrow nodes, placement and hit targets but paints nothing there, so an idle
edge is still trimmed by dragging it and shows its handle while pressed. The
handle is an end-cap: a rounded bar on the boundary side of its fixed box with
an open chevron pointing the way the edge moves
(`SubtitleSegmentVisualContract.boundaryHandlePath`); the retained lane, the
live trim overlay and the SwiftUI press glyph share that one path.

Idle chrome on the retained lane:

- A subtitle segment whose speaker has a colour carries a `3 pt` stripe in
  that colour on its leading edge when it is at least `14 pt` wide; below the
  box LOD the dense bar itself takes the speaker colour. Highlighted and
  moving segments drop both so their state colour stays unambiguous.
- An idle silence uses the same muted line colour as an idle subtitle with a
  `[2, 2]` dashed outline; a highlighted silence is solid. The boundary-adjusted
  alert keeps its own `[4, 3]` dash.
- The typing-effect glyph sits in the top-leading corner, above the start
  handle, at `9 pt`.

Arrow hit targets remain usable at clip/subtitle edges and at the first and last
visible segments. A quick arrow move remains Trim. Holding either arrow for the
shared `0.4 s` threshold inside `18 pt` cancels that transient Trim preview and
continues the same touch as whole-item Reorder.

## Snapping

`SubtitleBoundarySnapping` owns the base threshold:

```text
max(6, round(normalizedFPS * 0.098))
```

The user's magnet strength multiplier is `1 + step * 0.1`; default step `0`
means multiplier `1.0`. The resulting default is six frames at 24/30/60 fps and
about twelve frames at 120 fps. Playhead snapping uses its separately scaled
threshold. Boundary-attachment detection may use its own four-frame distance.

Snapping has no velocity-damping contract. Adding one requires an explicit
product change and focused tests.

## Merge, overwrite and delete

- Approaching a neighbor first pauses at the snap point to confirm gap removal.
- Continuing after attachment may adjust the shared boundary.
- Reaching an actionable boundary highlights the candidate and exposes
  `Merge | Overwrite | Delete`.
- Continuing the gesture may merge and extend toward the next boundary.
- `Delete` removes only the receiving/covered candidate selected by the
  proposal.
- Attached and detached segments use the same proposal rules.
- Impossible actions remain visible but disabled so the menu geometry does not
  shift.
- Closing exactly one silence gap at the neighboring real subtitle boundary is
  a plain snap and opens no overwrite popup.
- Once the dragged range fully covers any real subtitle, including when a
  silence row lies between the two subtitles, the proposal is mandatory and
  exposes `Merge | Overwrite | Delete`. The model must not remove or overwrite
  that real subtitle before the user chooses an action.
- Reorder never creates an overwrite proposal and never deletes a crossed
  real or silence item. It only changes independent item order and exact frame
  ranges.
- Releasing a boundary operation never deletes automatically. Any resulting
  overwrite confirmation keeps the dragged subtitle and applies covered
  changes in one transaction; Cancel restores the complete source presentation.

The gap-close and real-subtitle-coverage rules above are a protected
distinction. Do not use “a silence row is present” as a general
proposal-suppression condition. Any alternative must distinguish boundary-only
gap closure from complete real-subtitle coverage and retain the same focused
tests.

## Zoom range

- Displayed zoom percent and visible timeline width are monotonic from `0%`
  through `100%` on every supported iPhone/iPad viewport.
- A resource cap must not make later percentage steps visually inert. The
  retained page stays viewport-bounded while logical content width continues
  to `maximumScale`.
- If the logical-width policy is replaced, the acceptable alternative is a
  viewport-aware percent mapping or equivalent virtualization that preserves
  real visual growth at every displayed step; silently saturating near `78%`
  is forbidden.

## Multi-selection and overlap

- Selection movement preserves each selected segment's duration.
- Drop reorders by exact frame. After a committed move, every real or silence
  segment whose start or end differs from the saved baseline receives the
  warning-yellow timing accent on each visible time tag. Successful project or
  SRT save clears both real and silence timing accents.
- The action popup always retains three slots in one row.
- Overlap-error chrome is dimmed when unselected and full-strength when
  selected.
- Long press does not create a second overlap-highlight state; selection is the
  highlight owner.

## Segment text and time tags

Subtitle block text uses:

- a line count derived from block height and line advance;
- CoreText soft wrapping based on block width;
- one tail truncation over the resulting text surface;
- a maximum of twenty explicit input lines;
- fixed screen-space glyph and chrome sizes during zoom.

Time tags default to `MM:SS.CC` and may switch to `MM:SS` at larger editor text
sizes. `SubtitleRowTimeLabelPolicy` also supports absolute frame display.
`SubtitleEditorTimeTagVisibilityPolicy` owns normal/edit-mode visibility, while
`SubtitleEditorEditModeRowEmphasisPolicy` owns selected-row emphasis and
non-selected row tone. Warning, overlap, unsaved and gap colors retain their
semantic priority. No-op, cancelled and within-tolerance releases remain
unmarked; overlap-error red overrides unsaved timing yellow. A successful
project or SRT save resets the timing baseline and restores normal tag colors.

Selection borders and time tags keep sufficient horizontal separation.

## Editor layout

- The editor scrollbar is vertical scrolling only.
- `EditorWidgetLayoutHandleView` owns the dedicated L-shaped editor/video split
  handle.
- Resizing through the split handle must not change scrollbar semantics.
- Layout changes preserve the selected subtitle, current project frame and
  keyboard/edit scene.

## Script authoring

Text import through `ScriptTextImport`:

- skips empty lines;
- creates one contiguous subtitle segment per non-empty line;
- estimates duration from language-specific character rate within bounded
  minimum and maximum durations.

Script mode:

- starts from the Voice panel's `Script` action;
- shows the Voice label as the active red indicator;
- maps the special widget to Previous, Next, Restart and Record;
- defaults recording to `wav`, with `m4a` available in Settings;
- tracks each segment as `idle`, `recording` or `recorded`;
- ripple-shifts later segments when the recorded segment grows;
- archives the prior temporary artifact before Restart records a replacement.

Saving SRT with recorded artifacts creates a companion directory, exports
recordings in segment order and writes the mixdown. Segments without a valid
artifact are skipped. The companion directory and its recording filenames use
the stem of the SRT filename the user actually saved; an existing directory
receives a deterministic numeric suffix instead of being overwritten.

## Validation

Prove on the current representative project that:

- tap, body long-press Reorder and quick arrow Trim do not trigger one another;
- holding either boundary arrow for `0.4 s` within `18 pt` promotes the same
  touch from transient Trim to Reorder for real and silence rows;
- a silence `+` tap adds exactly one subtitle while a `0.4 s` hold starts its
  Reorder, including leading and trailing silence;
- Reorder shows one lifted item and shifts every crossed segment before
  release, including when it began on a boundary arrow;
- snap, merge, overwrite and delete select the intended segment;
- an exact one-gap close stays popup-free, while fully covering a real segment
  across that gap opens the three-action proposal before any model deletion;
- first/last arrows remain visible and touchable;
- multi-selection moves exact frames without changing duration;
- real-over-silence, silence-over-real and silence-over-silence Reorder preserve
  every UUID and duration, move every crossed item during preview and leave no
  canonical body or subtitle-text residue;
- silence left/right ripple preserves every real subtitle duration, adjacent
  silence seam movement preserves the combined span, outer edges remain fixed,
  and a zero-frame release deletes once and is restored by one Undo;
- save/reopen restores silence UUID, order and frame range while SRT readback
  contains only the real cue timings;
- a boundary-length change is visible during the drag and remains at the
  released frame without requiring another input;
- no-op and self-snap releases at the first, middle, last and gap-adjacent
  positions preserve ordering and all frame ranges;
- moving away and then returning to the original range restores the original
  live geometry before release and commits no document, Undo or save change;
- attached seams draw once, detached seams remain independent, and the selected
  subtitle's two diamonds stay topmost and active through every live delta in
  normal and edit mode;
- reorder previews hide every affected old-position body/text, show only the
  directly moving item with black/white/red move style, retain every crossed
  item's existing style at its new slot, and show no source ghost or overwrite
  seam;
- holding a body without horizontal movement never starts edge scrolling;
- after real horizontal movement, holding in the left `0...20%` or right
  `80...100%` band of the current viewport scrolls continuously at fixed
  `360 pt/s`; leaving the band, release, cancel and app deactivation stop
  scrolling immediately;
- reorder cancellation restores the complete canonical order in the same
  callback, and release exposes the committed order before returning while the
  retained live path stays within the input callback budget;
- cancelling any boundary overwrite proposal restores every source frame,
  highlight, ghost and guide in the same callback;
- block text remains present and correctly wrapped at every zoom;
- timeline width continues to grow at every displayed step from `77%` through
  `100%` on a 1,366-pt iPad viewport;
- edit-mode time tags, warnings and row emphasis remain correct;
- Script import creates no empty segment and recording ripple stays contiguous;
- the complete playhead remains centered while every timeline surface moves
  together during drag, playback and zoom.

For 240-Hz interaction proof, collect at least 240 samples per operation on the
representative 1,288-subtitle project. Input callback through retained text,
arrow, diamond and dashed-guide application must stay within the input
callback budget with zero overruns, zero per-sample full/static-surface rebuilds and zero whole-
document snapshot materializations. Finger-up must present the terminal result
before the callback returns, with exactly one canonical revision, undo entry
and save request for an actual mutation. The physical 120-Hz presentation gate
is `p95 <= 8.333 ms` with zero timeouts.
