# ACTION_ITEMS

Only durable unfinished outcomes belong here. Immediate shift work belongs in
`KPD_OWNER_DIRECTIVES.md`; methods and acceptance rules belong in repository
skills. Delete an item when it is complete.

## P0 — owner-observed interaction closure

### Project popup Canvas visual parity — HOLD

- When the user opens the Project popup, render its container, scrim, border,
  depth, typography, controls and safe-area placement through the existing
  editor Canvas style and theme palette rather than a separate popup chrome.
  Preserve project-list, open, save, rename, delete, selection, dismissal,
  keyboard, accessibility and project-data behavior exactly; do not duplicate
  project state or alter iPad/iPhone layout semantics. Verify dark, white and
  split Canvas appearances and direct touch dismissal/open flows against the
  same presentation owner.

### Subtitle preview popup placement restoration — HOLD

- Restore the selected subtitle's marker/warning preview popup to its previous
  panel-relative horizontal anchor, before the content-width alignment-guide
  change. Keep its current vertical selected-row anchor and text-width sizing;
  only placement reverts. The popup must not cover the source subtitle row or
  drift with its content width, and marker/warning taps, dismissal, scrolling,
  edit-mode suppression, theme chrome and accessibility behavior must remain
  unchanged on iPad and iPhone.

### Accent-theme warm-neutral hierarchy — HOLD

- Keep the persisted raw identifiers and current menu order stable, but treat
  the final three `EditorAccentTheme` choices as white-mode variants with a
  clearly ordered three-step warm-white surface ramp (least to most warmth),
  never pure white. Across every split-theme polarity, replace pure-black
  surface tokens with deep neutral gray and pure-white surface tokens with the
  corresponding warm white. Preserve accent hue identity, readable text and
  control contrast, keyboard/touch-widget appearance routing, selection and
  waveform colors, and iPad/iPhone theme persistence.

### Timeline marker clip-midline presentation — HOLD

- Render every persisted timeline marker a second time at its exact frame-to-X
  coordinate on the vertical center line of the clip-segment lane, aligned to
  the waveform's shared horizontal baseline/parallel rule. This must be a
  presentation-only counterpart of the existing marker: retain one marker
  identity with no duplicate document, undo, save or store entry. Keep both
  presentations synchronized through playback, drag, pinch and zoom across
  static and retained/GPU fallback surfaces; render above clip backgrounds but
  below interactive clip/subtitle handles. Preserve current marker hit targets,
  memo/chapter behavior, colors, accessibility and tiny-segment visibility.

### Chapter-item editing and stepped cancellation — HOLD

- Add localized, accessible Edit and Delete controls to every Chapter-list
  item. Edit must open that item's chapter-edit screen immediately, without an
  intermediate selection step; Delete must retain the existing intentional
  confirmation and exact chapter/marker-data mutation behavior. Treat Chapter
  list and chapter edit as two explicit navigation levels under one owner: a
  Cancel from chapter edit closes only that screen and returns to the Chapter
  list, then the next Cancel closes the list and returns Home. Never let one
  Cancel skip a level, leak an editor responder or keyboard, or discard the
  existing unsaved-change policy. Preserve list scroll/selection position,
  accessibility focus, iPad/iPhone layout, and normal back/dismiss behavior.

### Mouse-only full software-keyboard presentation — HOLD

- Treat a connected pointing device as independent from physical-keyboard
  capability. Whenever the user enters any editor text field with a mouse (or
  other pointer) connected but no hardware keyboard present, immediately
  request and retain the full-size iPad software keyboard; never substitute a
  compact, floating, docked-minimized or accessory-only keyboard presentation.
  Keep the existing edit-mode and keyboard-hide transitions, focus/selection,
  safe-area geometry, theme-derived keyboard appearance and iPad/iPhone text
  entry behavior intact. A real hardware keyboard may retain its established
  no-software-keyboard contract, but pointer-only input must not suppress or
  downgrade software keyboard presentation.

### Auto Caption settings content-width layout — HOLD

- Replace the Auto Caption settings container's narrow fixed width with a
  content-driven ideal width: measure the localized setting labels, current
  values and action controls, then add the existing Canvas insets and clamp
  only to the current safe viewport. On iPad the dialog must expand enough to
  show ordinary settings text without cramped wrapping, clipping or control
  overlap; when the safe-width maximum is reached, use stable wrapping and
  internal scrolling rather than narrowing the text column further. Preserve
  model/engine selection, values, keyboard and focus behavior, dismissal,
  accessibility, theme chrome and the appropriate iPhone compact layout.

### Transport jump-interval button label — HOLD

- On the annotated time-navigation control in the right transport widget (the
  current `<<`/`>>` jump action), show the currently configured jump duration
  directly on the button in the existing localized time format. The displayed
  value and the actual seek interval must read from one source of truth and
  update immediately after a setting change, scene restore or control remount;
  never leave a stale label. Keep direction/icon affordance, hit target,
  repeat/press behavior, Canvas styling, accessibility value and compact
  iPhone layout intact, without changing source FPS, frame quantization or the
  underlying configured interval.

### Subtitle-reorder canonical-suppression regression — HOLD

- Restore the protected Reorder preview contract for every moving and crossed
  subtitle: suppress its complete canonical source body, text and all original
  borders while the session is active, including any blue selection outline.
  Render exactly one live replacement per affected subtitle with a black fill,
  solid red outline and fully white text on every wrapped line; gray secondary
  lines, old-position remnants and blue outlines are forbidden during Reorder.
  The live replacement remains the only selection presentation until release
  or Cancel. Cancel must restore the canonical order and its normal chrome in
  the same callback; release must atomically replace the preview with the
  committed order. Keep the existing single interaction owner, exact frames,
  text layout, handles and 240-Hz transient path intact.

### Marker, timeline and subtitle-editor batch — HOLD

This subsection is the single queue and execution protocol for `MTE-01` through
`MTE-18`. It does not authorize implementation, localization changes, tests,
builds, installs or runtime operation. Start only after the owner explicitly
re-authorizes this named batch. At that point, inspect the live worktree and
`ACTION_ITEMS`, preserve unrelated work, and reconcile any overlapping
edit-mode/timeline changes before editing. Keep the batch open until every item
and the batch-closure lane below passes; a partial pass does not close it.

#### Marker, chapter and preview behavior

1. `MTE-01` — Chapter-panel copy must preserve the exact project time of the
   first marker instead of forcing it to `00:00`. A separately named external
   export format may retain a required zero-origin rule, but that rule must not
   leak into ordinary Chapter copy.
2. `MTE-02` — Add a localized Delete action at the lower left of the marker
   memo popup. Keep Cancel and Save on the right, require an intentional delete
   confirmation path, and preserve the popup's keyboard behavior.
3. `MTE-03` — Replace the marker memo header's `Frame N` presentation with the
   project's existing timecode presentation. The marker remains stored and
   mutated by exact project frame; only the displayed representation changes.
4. `MTE-04` — Enable the Move Marker action in the trackpad double-tap popup
   whenever a marker can be moved. When several markers exist, show a right-side
   list that reuses the subtitle-editor right-preview card presentation. Choosing
   a card moves that marker, with its identity, memo and chapter intact, to the
   exact current project frame captured for the action. A destination collision
   must never silently replace or delete another marker.
5. `MTE-05` — Treat the marker flag and warning icon as a two-slot trailing
   cluster. When only one exists, place it in the rightmost slot; when both
   exist, preserve their deterministic order. Shipping and retained editor
   surfaces must use the same placement policy.
6. `MTE-06` — Derive marker-flag color from trimmed marker content rather than
   persisted visual state: neither chapter nor memo is red, chapter only is
   blue, memo only is yellow, and both are green. Use theme-owned palette roles
   on every marker-flag surface; tune red and green within their semantic color
   families and verify contrast in every supported theme.
7. `MTE-07` — Let a long warning-preview message wrap and expand the right-side
   preview card downward. Keep the top anchor stable; grow only to the safe
   viewport bound, then use internal scrolling instead of clipping text or
   covering controls.
8. `MTE-08` — Apply the requested 70% dimming treatment to the warning-preview
   card background through the theme palette while preserving readable text,
   icon and focus contrast.

#### Timeline rendering and geometry

9. `MTE-09` — Make subtitle-segment level of detail continuous while zooming
   out: readable widths render as colored boxes, narrower widths collapse into
   colored lines whose thickness carries the segment density, and extreme zoom
   merges those lines into a filled area. Borders must not disappear at an
   intermediate threshold. Static and retained surfaces must share the same
   monotonic policy without changing subtitle data, timing or hit targets.
10. `MTE-10` — Keep waveform color on one theme-owned blue role in idle, touch,
    drag, release and playback states. Remove the temporary yellow playhead/touch
    color from both retained/GPU and fallback waveform paths, and update any
    localized Help text that promises the old yellow behavior.
11. `MTE-11` — Composite the waveform in front of the clip-segment background so
    it remains fully legible. Keep clip borders, titles, selection, trim handles
    and other interactive chrome above the waveform instead of moving the entire
    waveform over every clip control.
12. `MTE-12` — When the time/frame widget is hosted by the video widget, pin it
    inside the video player's lower-left corner and separate it from the visible
    `L` handle by exactly one physical pixel on the left and bottom
    (`1 / displayScale` points). Preserve safe-area and split-layout behavior.
13. `MTE-13` — Extend the playhead tail through the ruler's solid one-second-mark
    region. Derive the endpoint from the ruler's shared geometry so it stays
    aligned at every supported scale and layout.

#### Trackpad detail and shuttle gestures

14. `MTE-14` — Enter long-press detail-search at `x1.0` while keeping
    horizontal movement frame-exact. Center a vertical ruler in the detail-drag
    touch widget and show `x0.1` through `x1.0`; held vertical movement must
    select the visibly corresponding rate so the user sees each change while
    dragging. The entry `x1.0`, active ruler tick, knob label/shape and guide
    must read from one rate state; replace the former `0.25`/`0.5`/`0.7`
    detent-only contract without creating document/undo/save churn.
15. `MTE-15` — In double-tap shuttle mode, make knob shape follow shuttle speed:
    circular at `1x`, progressively more elliptical at intermediate steps, and
    the defined full ellipse at `6x`. The red knob, green counterpart, `xN`
    label and playback guide must all read from one rate/mode state.

#### Subtitle-editor presentation

16. `MTE-16` — Add a localized speaker-filter control immediately left of the
    subtitle-editor search control with `S1`, `S2`, `S3`, `S4`, and `All`; `All`
    is the default. Compose the selected speaker with search when producing the
    visible editor rows, and include a multi-speaker row when it contains the
    selected speaker. Do not mutate, retime, reindex, save or hide timeline
    subtitle segments, and preserve stable row identity, selection, playhead and
    edit-session truth when a row is filtered out and later restored.
17. `MTE-17` — On edit-mode exit, synchronously publish the post-cache subtitle
    state before the owning input callback returns so normal mode immediately
    restores correct segment text and boundaries. Reconcile this with any live
    keyboard/edit-mode work; preserve draft commit, focus exit, selection,
    boundary controls, drag behavior and normal-mode return as one round trip.
18. `MTE-18` — Make portrait edit entry visibly complete with either a software
    or hardware keyboard. The supplied `00.00.06 (7)` log at commit `c2e75c1`
    classifies the reported failure as presentation/anchoring rather than a
    missed button action: two portrait attempts returned from the button with
    `logical_session_published=true` and `screen_mode=editor_text_editing`, but
    the layout still reported `ui_mode=portrait_normal`; the focus viewport then
    fell to its `1`-point sentinel, emitted repeated `contract_16_violation`
    records, and recreated/retried the target text input before focus settled.
    Keep keyboard-compressed geometry separate from semantic editing state:
    portrait-normal geometry may remain while a hardware keyboard suppresses
    the software keyboard, but edit-row presentation, the target text surface,
    navigation routing and accessibility state must derive from the live editing
    session. Publish that visible edit state in the entry callback, keep the last
    valid viewport/row anchor while replacement geometry is nonviable, preserve
    the target row's center across row-metric/index changes, and prevent stale
    text-input teardown from cancelling the winning focus acquisition.

#### Future execution and batch closure

- Execute in dependency order: exact marker/editor state and shared policies;
  popup/layout presentation; static/retained rendering; gesture-mode state;
  localization and focused tests; then representative runtime proof. Reuse one
  owner policy per behavior instead of forking SwiftUI and retained paths.
- Put every new shipping label and accessibility string in the English-base
  localization pipeline; do not hard-code display text in Swift.
- Add focused automated proof for exact first-marker copy, marker move/content
  preservation and collision safety, all four color states across themes,
  trailing-lane parity, warning wrap/dimming, monotonic zoom LOD, waveform
  color/layer order, one-pixel widget geometry, ruler-tail geometry, both knob
  shape/rate policies, speaker-filter/search composition, and the
  normal-edit-normal refresh round trip. Add a portrait edit-entry matrix for
  software keyboard, hardware keyboard, explicitly hidden software keyboard and
  rotation with a live session; assert semantic edit presentation independently
  of layout mode, synchronous target publication, stable row anchoring after the
  first valid viewport, and uninterrupted focus ownership.
- After focused checks and the serialized build pass, use a representative
  real-media/real-subtitle project on iPad and iPhone to record the actual copy,
  popup selection, pinch, waveform touch/release, long-press vertical drag,
  double-tap shuttle, filter, portrait edit entry and edit-exit sequences. For
  portrait entry, record direct entry while already portrait and rotation into
  portrait with software and hardware keyboards separately. A source pass,
  build or static screenshot alone cannot close motion or visible-state items.

### Current physical closure

- On the representative long project, finish the real-finger iPad/iPhone
  session for direct touch, navigation-widget drag, pan, pinch and trim. Confirm
  every input frame updates its visible transient state without a later drag or
  tap, while document, undo and save commits remain coalesced at interaction
  completion. Judge the fixed-center playhead, video, ruler, waveform, clips,
  subtitle blocks/text, active editor, selection border and highlights from one
  exact project frame in normal, software-keyboard and real external-keyboard
  modes.
- Preserve first/final trim controls, live destination previews, one
  document/undo/save commit on release and restored cut-delete controls after
  reopen.
- Stop video-panel scrolling from leaking into the subtitle editor while
  preserving each panel's intended scroll and gesture ownership; rerun the
  physical UI selector after enabling iPad UI automation.
- Prove explicit software-keyboard hide stays hidden for at least five seconds
  and until deliberate re-entry.
- Use a real decelerating-finger drag to compare
  `AISS_RELEASE_SEEK_PRIMING` OFF/ON. The current 686 constant-velocity pair
  passed 11/11 in both arms and proved reverse count zero, but issued no priming
  request and therefore cannot decide this gate.

## P1 — release gates

### Current physical candidate

- Complete one owner-observed iPad/iPhone session covering:
  - `I` alignment and exact subtitle-boundary updates;
  - drag/playback/pinch synchronization and no textless segment;
  - first/last clip and subtitle trims;
  - first/middle/last editor focus with software and hardware keyboards;
  - 0/50/100% round trips and real `AVPlayerLayer` pixels;
  - shuttle, save-on-exit and current release-note gates.
- Report synchronous input work, visible presentation, raw display stalls and
  decoder settle as separate metrics from the same session.

### Retained surface and harness

- After iPad UI automation is enabled, run
  `ProjectOpenVideoLoadUITests/testPhysicalHowToFilterSubtitleRetimeDragLeavesViewportIndexEvidence`
  and audit its current-session JSONL through
  `TimelineRetainedLaneResidencyPolicy` for trim/retime resident-page changes.

### Compatibility and export

- Do not ship a native LumaFusion-package compatibility claim yet. LumaFusion
  5.5.1 launched on the iPad but rejected the current 30-minute/1,000-cue
  synthesized `.lfpackage`; close this only with a vendor-documented schema or
  an accepted user-owned sample, then prove linked media and first/middle/last
  editable text/timing.
- Export and reopen the current Taption project, then import its FCPXML/FCP
  outputs in Final Cut Pro once that application is available. Verify relink,
  single-track clip order/in-out and first/middle/last editable caption
  text/timing.
- Unlock the paired iPhone and repeat the completed iPad burned-subtitle export
  proof for codec, orientation, duration/FPS, audible audio, styled
  first/middle/last captions, cancellation, peak RSS and thermal behavior.
- Approve the current codec packet: legal notice, binary size, App Store
  dependency risk and final release-ready intent remain owner/account gates;
  current-device AV1 proof is complete.
- Supply an accepted reference transcript plus the required proof logs before
  running and approving the Whisper/VAD benchmark gate.

### App Store closeout

- Sign in to App Store Connect, enter the prepared 686 metadata and screenshot
  families, then verify saved screenshots, review notes, paid-upfront price, no
  first-release IAP and Data Not Collected. Rerun the submission packet with
  `--require-ready` only after the account-side probe matches 686.

## Acceptance

- Current source and current-session evidence outrank historical material.
- Build/install/readback does not prove user-visible behavior.
- Physical installs with changed app code follow `$taption-release-version`.
