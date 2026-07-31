# Subtitle segment UX contract

This document defines the current subtitle-segment interaction contract. Do not
change the established normal-mode editor UI unless the owner explicitly asks.
Newer instructions in `KPD_OWNER_DIRECTIVES.md` may change edit-mode behavior.
`KEYBOARD_INPUT_SCENES.md` is authoritative for text-edit entry and exit.

## Interaction model

1. A single tap selects a subtitle segment.
2. Holding a selected segment body for `0.4 s` enters Move mode.
3. Dragging a boundary arrow enters Trim mode and never starts Move.
4. A sweep selects multiple segments and exposes one horizontal
   `Merge | Overwrite | Delete` menu.
5. Multi-selected blocks move directly by drag; there is no separate Move
   button.
6. An outside tap clears the applicable popup, proposal or selection state.
7. Text editing starts and ends only through `KEYBOARD_INPUT_SCENES.md`.

Move preserves segment duration. Trim changes only the selected boundary.
Selection, Move, Trim and popup handling are mutually exclusive, with priority
`Popup > Trim > Move > Select`.

## Gesture limits

`SubtitleSegmentLongPressMergeGesturePolicy` owns:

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

The immediate visible state includes the complete subtitle block: fill and
border, subtitle text, arrows, attached diamonds and guide lines, snap/merge
styling, and every segment whose frame range changes. These surfaces use the
retained live-delta path and share the `4.167 ms` 240-Hz input budget in
`EDITOR_INPUT_CALLBACK_VISIBILITY.md`. A full document/static-surface rebuild
per sample is forbidden.

## Boundary arrows

Arrow visibility is determined by segment width, selection and neighboring
geometry, not zoom duration.

- When both arrows fit, they appear inside the segment.
- When they do not fit, a selected segment may place them outside the block.
- A narrow unselected segment may hide them.
- Neighbor-facing arrows yield when the required seam gap is unavailable.
- A selected segment is exempt from neighbor-hiding rules.
- The sorted visible block set is resolved in one linear pass.

Arrow hit targets remain usable at clip/subtitle edges and at the first and last
visible segments.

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

The two rules above are a protected distinction. Do not use “a silence row is
present” as a general proposal-suppression condition. Any alternative must
distinguish boundary-only gap closure from complete real-subtitle coverage and
retain the same focused tests.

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
- Drop reorders by exact frame and highlights only changed segments.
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
semantic priority.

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

- tap, long-press Move and arrow Trim do not trigger one another;
- snap, merge, overwrite and delete select the intended segment;
- an exact one-gap close stays popup-free, while fully covering a real segment
  across that gap opens the three-action proposal before any model deletion;
- first/last arrows remain visible and touchable;
- multi-selection moves exact frames without changing duration;
- a boundary-length change is visible during the drag and remains at the
  released frame without requiring another input;
- block text remains present and correctly wrapped at every zoom;
- timeline width continues to grow at every displayed step from `77%` through
  `100%` on a 1,366-pt iPad viewport;
- edit-mode time tags, warnings and row emphasis remain correct;
- Script import creates no empty segment and recording ripple stays contiguous;
- the complete playhead remains centered while every timeline surface moves
  together during drag, playback and zoom.
