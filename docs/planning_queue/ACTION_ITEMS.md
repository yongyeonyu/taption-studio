# ACTION_ITEMS

Only durable unfinished outcomes belong here. Immediate shift work belongs in
`KPD_OWNER_DIRECTIVES.md`; methods and acceptance rules belong in repository
skills. Delete an item when it is complete.

## P0 — source implementation complete; owner-observed closure remains below

### Bottom-menu Project popup Canvas visual parity — SOURCE COMPLETE

- When the user opens the Project popup from the bottom main-menu `Project`
  item, apply the existing editor Canvas popup style as-is: its container,
  scrim, border, depth, typography, controls and safe-area placement must use
  the same Canvas presentation owner and theme palette, not separate popup
  chrome. Preserve project-list, open, save, rename, delete, selection,
  dismissal, keyboard, accessibility and project-data behavior exactly; do not
  duplicate project state or alter iPad/iPhone layout semantics. Verify dark,
  white and split Canvas appearances and direct touch dismissal/open flows.

### Subtitle preview popup placement restoration — SOURCE COMPLETE

- Restore the selected subtitle's marker/warning widget to the annotated
  red-box anchor: use the existing panel-relative owner and keep it clear of
  the source subtitle row/video content. Size its vertical extent from the
  measured wrapped warning/marker text plus stable Canvas insets, growing and
  shrinking with line count instead of using a fixed height or clipping text.
  Keep marker/warning taps, text-width behavior, dismissal, scrolling,
  edit-mode suppression, theme chrome and accessibility behavior unchanged on
  iPad and iPhone.

### Accent-theme warm-neutral hierarchy — SOURCE COMPLETE

- Keep the persisted raw identifiers and current menu order stable, but treat
  the final three `EditorAccentTheme` choices as white-mode variants with a
  clearly ordered three-step warm-white surface ramp (least to most warmth),
  never pure white. Across every split-theme polarity, replace pure-black
  surface tokens with deep neutral gray and pure-white surface tokens with the
  corresponding warm white. Preserve accent hue identity, readable text and
  control contrast, keyboard/touch-widget appearance routing, selection and
  waveform colors, and iPad/iPhone theme persistence.

### Timeline marker clip-bottom presentation — SOURCE COMPLETE

- Render every persisted timeline marker's clip-segment presentation at its
  exact frame-to-X coordinate anchored to the bottom edge of the clip-segment
  lane, not its vertical center. During marker placement or drag, snap its
  project frame to the existing timeline snap candidates and publish that
  same snapped frame to every visible surface; do not add a second frame or
  X-coordinate conversion policy. Keep the presentation aligned with the
  waveform's shared horizontal baseline/parallel rule. This remains a
  presentation-only counterpart of the existing marker: retain one marker
  identity with no duplicate document, undo, save or store entry. Keep the
  bottom-anchored presentation synchronized through playback, drag, pinch and
  zoom across static and retained/GPU fallback surfaces; preview snapping
  remains transient and document/undo/save commits once on release, with
  cancel restoring the prior frame. Render above clip backgrounds but below
  interactive clip/subtitle handles. Preserve current marker hit targets,
  memo/chapter behavior, colors, accessibility and tiny-segment visibility.

### Chapter-item editing and stepped cancellation — SOURCE COMPLETE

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

### Mouse-only full software-keyboard presentation — SOURCE COMPLETE

- Treat a connected pointing device as independent from physical-keyboard
  capability. Whenever the user enters any editor text field with a mouse (or
  other pointer) connected but no hardware keyboard present, immediately
  request and retain the full-size iPad software keyboard; never substitute a
  compact, floating, docked-minimized or accessory-only keyboard presentation.
  Do not infer a typing keyboard from `GCKeyboard.coalesced` or
  `GCKeyboardDidConnect` alone: pointer-only accessories stay
  `connection_candidate_not_promoted`, while a real external typing keyboard
  keeps the existing shortcut/no-software-keyboard contract.
- Before subtitle-edit entry, clear stale notification-only hardware-keyboard
  presumption and reload the active responder's normal input views. On iPad,
  choose the iPad editing layout from device/scene identity and measured
  keyboard state; a narrow iPad must not fall into the phone
  `.keyboardFocused` path or mount the 54pt `KeyboardEditBarView`.
- The real subtitle text input must request the full software keyboard using
  the actual UIKit keyboard notification height; do not hardcode a fake height
  such as `498`, globally delete hardware-keyboard suppression, or change
  subtitle timing, timeline geometry, playback synchronization, export, strings
  or project format. Preserve explicit Hide, re-entry, row-to-row transfer,
  Return/Enter, Escape and F2 behavior.
- Log `hardwareKeyboard`, `layoutKeyboardHeight`, `uiMode`, `textEntryMode`,
  focus context, iPad window width/height, `bar.keyboard_edit` mount state and
  active-input suppression state. Add focused proof in
  `EditorInputScenePolicyTests`, `EditorUIModeTests`,
  `EditorWidgetLayoutTests`, `EditorKeyboardSuppressionClockTests`,
  `EditorTextInputNavigationControllerTests` and
  `SubtitleMultilineTextInputViewTests` for pointer-only classification,
  narrow-iPad layout, full keyboard routing, measured height, Hide and
  re-entry. Do not run simulator tests; use source/unit checks and real iPad
  logs, and report the real external-keyboard lane separately. If the owner
  later requires software-keyboard display while a real typing keyboard is
  connected, stop and report that as an explicit product-contract change
  before implementation.

### Auto Caption settings content-size layout — SOURCE COMPLETE

- Replace the Auto Caption settings container's fixed dimensions with a
  content-driven ideal width and height: measure the localized setting labels,
  current values and action controls, then add the existing Canvas insets and
  clamp only to the current safe viewport. The dialog must shrink vertically to
  the measured content instead of occupying an unnecessarily tall panel, while
  still expanding enough to avoid cramped wrapping, clipping or control
  overlap. If either safe-width or safe-height maximum is reached, use stable
  wrapping and internal scrolling only for the constrained axis. Preserve
  model/engine selection, values, keyboard and focus behavior, dismissal,
  accessibility, theme chrome and the appropriate iPhone compact layout.

### Transport jump-interval button value — SOURCE COMPLETE

- On the annotated interval control in the right transport widget, remove the
  triangle glyph and render only the currently configured jump duration as a
  numeric seconds value. The displayed seconds and the actual seek interval
  must read from one source of truth and update immediately after a setting
  change, scene restore or control remount; never leave a stale value. Preserve
  the existing `<<`/`>>` seek behavior, hit target, repeat/press behavior,
  Canvas styling, localized accessibility value and compact iPhone layout,
  without changing source FPS, frame quantization or the underlying configured
  interval.

### Subtitle-reorder canonical-suppression and blue-border regression — SOURCE COMPLETE

- At the first move input, suppress each moved or crossed subtitle's complete
  canonical source body, text and original border, including the blue
  selection outline that currently remains at its old position. Render exactly
  one live re-sorted replacement per affected subtitle with a black fill, solid
  red outline and fully white text on every wrapped line; gray secondary lines,
  old-position remnants and blue outlines are forbidden during Reorder. The
  red replacement is the only selection presentation until release or Cancel.
  Cancel must restore the canonical order and normal chrome in the same
  callback; release must atomically replace the preview with the committed
  order. Keep the existing single interaction owner, exact frames, text
  layout, handles and 240-Hz transient path intact.

### Marker, timeline and subtitle-editor batch — SOURCE COMPLETE

This subsection records the completed source implementation and focused proof
for `MTE-01` through `MTE-19`. The owner authorized the full queue; source
changes were reconciled against the live worktree, localized through the
catalog, compiled for iOS and build-for-testing completed without simulator
execution. Remaining owner-observed/device/account gates are intentionally
kept in the physical closure and P1 sections below.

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
10. `MTE-10` — Keep one high-resolution waveform source, sample density and
    raster/GPU path in idle, touch, drag, release and playback states. Dragging
    must not swap to a lower-resolution snapshot, alternate LOD, dimmed layer or
    fallback waveform; retained/GPU and fallback surfaces must present the same
    high-resolution result. Keep waveform color on one theme-owned blue role,
    remove the temporary yellow playhead/touch color from both paths, and update
    any localized Help text that promises the old yellow behavior.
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

14. `MTE-14` — Enter long-press detail-search at the configured detail rate
    while keeping horizontal movement frame-exact. Remove the vertical
    `x0.1`–`x1.0` ruler from the detail-drag touch widget and expose the rate in
    the Settings menu instead. Use `x0.5` as the default when no setting has
    been saved; route the localized setting and the detail-search rate through
    one state owner, without creating document/undo/save churn. Preserve the
    existing transient drag behavior, frame boundaries and playback guide.
15. `MTE-15` — In double-tap shuttle mode, make knob shape follow shuttle speed:
    circular at `1x`, progressively more elliptical at intermediate steps, and
    the defined full ellipse at `6x`. The red knob, green counterpart, `xN`
    label and playback guide must all read from one rate/mode state.

#### Subtitle-editor presentation

16. `MTE-16` — Add a localized speaker-filter control immediately left of the
    subtitle-editor search control with `S1`, `S2`, `S3`, `S4`, and `All`; `All`
    is the default. Put the current combined speaker-and-search result count in
    that same dropdown trigger as `<selection>: <count>` (for example,
    `All: 1,304`) and update it with every filter/search result; remove the
    separate `Captions: <count>` label that currently precedes the control.
    Compose the selected speaker with search when producing the visible editor
    rows, and include a multi-speaker row when it contains the selected speaker.
    Do not mutate, retime, reindex, save or hide timeline subtitle segments, and
    preserve stable row identity, selection, playhead and edit-session truth
    when a row is filtered out and later restored.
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
19. `MTE-19` — Stabilize normal-mode ↔ edit-mode subtitle presentation and the
    edit drag hot path without changing subtitle `startFrame`/`endFrame`, timing,
    project format, export output, established editing semantics, UI strings or
    release metadata. Remove or scope only the mode-branch implicit animation
    that can leave `EditorWidgetHostView` and `EditorFrameHostView` retained
    timeline hosts visibly mounted together; a transition must expose one
    canonical host/surface, with no old segment body, border or text behind its
    replacement. Keep `TimelineFrameXTransform` as the sole frame→X transform
    and retain `preservePlayheadViewportAcrossEditorModeTransition` as the only
    transition geometry writer. Generate `logicalContentWidth`, actual
    `viewportWidth`, and `contentOffsetX` from one presentation owner/packet,
    then consume that exact geometry in `TimelineViewportCanvas`,
    `SubtitleGlobalCanvasView`, `TimelineSegmentSurfaceHostView`,
    `WaveformPanelView`, and `SubtitleFrameTrackView`; do not independently
    recompute a canonical width from each surface's `GeometryReader` or reduce
    frame geometry merely because the video player narrows the edit viewport.
    Keep logical content width stable across modes and throughout a drag, using
    viewport/offset presentation changes instead. While a subtitle segment is
    moved or a boundary is adjusted, retain transient preview and
    `wholeSegmentMoveCanonicalHiddenSegmentIDs`, update only the moving and
    affected retained nodes, and defer document snapshot/subtitles-revision,
    whole-list sorting, whole-cache regeneration, undo and save to one release
    commit. Before implementation, inspect the named editor-canvas, landscape
    layout, timeline-panel, zoom-state, viewport, global-canvas, subtitle-frame,
    retained-host and video-panel owners; add focused non-simulator proof for
    transition geometry, duplicate-host absence, frame-cache invalidation,
    drag-time content-width stability, main-actor work, and release-only
    document/undo/save mutation.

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

## P1 — source maintenance and release gates

### Conservative redundant/dead function audit

- Audit production Swift and repository-owned build scripts for functions that
  are provably unused, repeat the same side effect through competing owners, or
  complete work whose result is never consumed. Start with compiler/index-aware
  evidence and manually verify every declaration, overload, protocol witness,
  selector, SwiftUI entry point, callback, reflection/string lookup and call
  site before deleting or merging code; text-search counts alone are not proof.
- For each accepted candidate, retain one named owner and one behavior path,
  preserve public/API and localization contracts, gesture/frame accuracy,
  logging required for diagnostics, async cancellation, thread/actor isolation,
  cache ownership, accessibility and error handling. Do not fold paths that
  differ in lifecycle, observable timing, user-visible state, persistence,
  undo/save, device handoff or feature-gated behavior merely because their
  bodies look similar.
- Keep the change set small and independently verifiable: document each
  removed or unified symbol with its former call sites and replacement owner in
  the commit, run its closest focused source/unit proof, and build the smallest
  affected target. Treat an inconclusive candidate as retained code rather than
  speculative cleanup; no project format, subtitle timing, export result or UI
  behavior may change.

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
