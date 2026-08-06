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

## P1 — planned development, source maintenance and release gates

### Theme-specific chrome contrast and waveform identity — PLANNED

- Give the annotated editor chrome its own semantic palette roles instead of
  reusing the current blue/cyan/white treatment: subtitle-editor selection
  stripe, selected-row trailing close control, editor scroll thumb, ruler
  labels and major ticks, timeline-overview marks, and the pencil/edit control.
  Apply the role separation to every supported accent theme and to both iPad
  and iPhone layouts without changing hit targets, selection, scrolling,
  editing or accessibility behavior.
- Assign every accent theme a visibly distinct waveform color through one
  theme-owned waveform role shared by idle, playback, drag, pinch, retained
  GPU and fallback surfaces. This owner decision supersedes the completed
  single-blue waveform appearance, but not its high-resolution and
  state-invariant rendering contract.
- Pure white is forbidden in white-theme surfaces and foregrounds. Build the
  white variants from an ordered warm-white ramp with enough separation to
  distinguish adjacent panels without excessive brightness. Dark-theme
  foregrounds that currently read as pure white must use a very lightly gray
  off-white while preserving readable contrast.
- Resolve icon foregrounds from the actual control background, not a generic
  white token. In every white or split-theme polarity, the pencil and all
  other annotated icons must remain visible and meet the existing contrast
  contract; white-on-warm-white or white-on-light-accent states are forbidden.
  Keep semantic warning, destructive, marker, selection and playback meanings
  intact and avoid hard-coded per-view color exceptions.

### Adaptive retained-page capacity and I/O throughput — PLANNED

- Increase the current bounded retained timeline-page capacity from its
  four-viewport baseline to an adaptive target of 5–10 viewports when the
  active hardware tier and `AdaptiveCacheByteAllocationPolicy` byte budget
  permit. Ruler, waveform, clip and subtitle surfaces must share the same
  logical frame interval and generation; the cache must remain byte-capped and
  must contract immediately under memory or thermal pressure.
- Maintain directional residency during fast trackpad and direct-touch
  movement. As a page leaves the retained window, begin filling the next page
  in the movement direction immediately while preserving a trailing safety
  page. Publish a completed generation atomically so a gesture never exposes
  stale geometry, mixed page generations or a cold synchronous rebuild.
- Improve effective input/output throughput with bounded coalesced reads,
  reusable larger buffers and resource-tier-aware asynchronous lanes. File
  I/O, decode, raster preparation and allocation-heavy work must remain outside
  main-actor input callbacks. Preserve cancellation, backpressure, task
  expiration, data integrity and progressive recovery instead of raising
  concurrency without a measured byte budget.
- Preserve source FPS, frame boundaries, subtitle timing, project data and
  export output. Visible playhead, ruler, waveform, clip and subtitle surfaces
  must remain synchronized throughout refill, eviction and pressure recovery.
- Acceptance requires synchronous input work p95 at or below 4.167 ms and
  physical-display presentation p95 at or below 8.333 ms on the representative
  connected iPad project. Record cache hit/miss counts, resident bytes and
  frame range, eviction/refill latency, queue depth, bytes per second, I/O wait
  time and stale-generation rejection so capacity and throughput gains are
  distinguished from hidden visual stalls.

### Opt-in speech-detail timeline visualization — PLANNED

Use this item as the development prompt for the next owner-authorized feature
branch. The product goal is not to compete with Whisper or VAD accuracy. It is
to let a subtitle editor visually locate a likely utterance start faster than
with the amplitude waveform alone, especially around breath, low-energy speech
and consonant onsets. Do not claim that this visualization identifies a word or
its lexical boundary.

#### Execution and isolation boundary

1. Do not implement this item directly on `main`. After the owner explicitly
   authorizes execution, start from the exact clean `main` SHA selected for the
   experiment, create a separate worktree and use
   `codex/voice-visualization-lab`. Keep the feature in a Draft PR until the
   owner accepts its visual usefulness and measured cost; do not merge it as
   part of unrelated current work.
2. Default the feature to Off/Standard so the existing waveform-only path,
   project-open cost and timeline layout remain unchanged. Do not bump the app
   version merely for a simulator or source prototype. If changed app code is
   later installed on a physical device, route that cycle through
   `$taption-release-version` and keep install/readback separate from visible
   behavior proof.
3. Keep this branch limited to analysis, cache, rendering, settings,
   localization and focused proof for this feature. Do not change subtitle
   text/timing, source FPS, frame quantization, clip mapping, project format,
   export output, recognition routing or speaker assignments.

#### User setting and display modes

4. Add one localized, accessible timeline-audio visualization setting with
   these initial modes; layers 1–3 are one product set rather than three
   independent switches:
   - `Standard`: existing amplitude Waveform only.
   - `Speech Detail`: Mel Spectrogram + Spectral Flux Onset Markers + RMS
     Energy Envelope + existing Waveform.
   - `Voice Detail`: the complete `Speech Detail` stack + Voice State Strip.
5. Persist the selection as a user UI preference, not project content. Existing
   and new installations start in `Standard`; opening or exporting a project
   must not rewrite it because this preference changed. Put every visible mode,
   Help and accessibility string through `$taption-localize-ui`; shipping text
   remains English.
6. In `Standard`, do not schedule spectrogram, flux or voice-state work. If a
   cached detail analysis exists, leave it dormant. Selecting a detail mode
   expands the layout and presents the already-available waveform immediately;
   missing detail tiles fill progressively without blocking input. Returning to
   `Standard` restores the exact prior waveform-only geometry immediately and
   cancels or suspends nonessential analysis according to the current resource
   policy.

#### Five-layer visual contract

7. Present the final stack in this exact top-to-bottom order:
   1. **Mel Spectrogram** — time on X, speech-frequency energy on Y; use a dark
      navy ground with restrained blue/violet, cyan/teal and yellow energy
      highlights. This is a spectrogram, not a one-instant spectrum graph.
   2. **Spectral Flux Onset Markers** — thin cyan vertical markers only at
      thresholded positive spectral-change peaks. Marker height/intensity may
      encode confidence, but they must not look like confirmed word dividers.
   3. **RMS Energy Envelope** — one stable orange line showing smoothed loudness
      over time; keep it visually distinct from both the waveform and onset
      markers.
   4. **Amplitude Waveform** — retain the existing theme-owned blue waveform,
      its source resolution and its GPU/fallback parity.
   5. **Voice State Strip** — a thin, noninteractive rectangular band:
      turquoise for voiced-speech evidence, muted violet for unvoiced/noisy or
      breath-like evidence, and the dark ground for silence/no reliable voice.
      It is a signal-state aid, not speaker identity or recognized text.
8. Preserve the latest approved visual proportions as the starting target:
   make the spectrogram about 30% taller than the earlier compact draft, make
   the waveform presentation about 20% shorter than the earlier detail draft,
   and halve the immediately preceding Voice State band so it reads as a thin
   status strip rather than a sixth track. As a durable approximation, start
   near a `40 : 54 : 6` height split for spectrogram, combined
   onset/RMS/waveform region and Voice State Strip, then tune only from an
   owner-visible comparison. Express the result as display-scale-aware layout
   tokens; never hard-code pixels sampled from a mock image.
9. Keep the ruler, subtitle-segment lane, subtitle text, clip chrome, playhead,
   transport controls and every other UI element at its current size. When a
   detail mode is enabled, preserve the current waveform center Y and divide
   the visualization container's added height equally upward and downward.
   “Equally” describes the container expansion around that center, not equal
   heights for the five internal layers. Resolve safe-area/compact-layout
   limits without overlapping or scaling subtitle text and controls; iPad and
   iPhone must expose the same modes and timing semantics, with only resource
   and layout tuning allowed to differ.
10. Every layer, the fixed-center playhead, clips and subtitle segments must use
    one project-frame/time mapping. Keep `TimelineFrameXTransform` and the
    current audio/video absolute-frame mapping as the coordinate owners; never
    derive an independent pixels-per-second path for the spectrogram. Account
    for analysis-window center latency so an onset is drawn at its compensated
    source time with no cumulative drift through long media, trims, playback,
    pan, pinch or zoom.

#### Signal definitions for the first implementation

11. Feed all detail outputs from the same downmixed PCM timeline. Begin the
    research implementation with a versioned 16 kHz mono analysis branch, a
    25 ms Hann window, 10 ms hop, 80 Mel bands up to the available Nyquist
    limit and log-energy compression over a bounded display range. These are
    prototype defaults, not public file-format constants: record them in the
    cache schema and change them only with representative voice evidence.
12. Calculate spectral flux from the half-wave-rectified positive difference
    between adjacent normalized log-Mel frames. Use a local/adaptive noise
    floor, local-maximum suppression and a short minimum peak separation so
    steady vowels do not become dense cyan bars. Preserve a continuous score in
    analysis data even if rendering shows only accepted peaks. Compensate for
    window centering before mapping a peak to a project frame.
13. Reuse the current RMS implementation or its shared primitive rather than
    creating a conflicting loudness definition. Produce a display envelope at
    the common analysis timebase with modest attack/release smoothing; smoothing
    must not move the underlying timestamps or become a second VAD decision.
14. Derive the first Voice State Strip from current VAD/speech-range evidence
    plus inexpensive first-party voicing features such as periodicity/HNR,
    zero-crossing rate and spectral shape. Add hysteresis sufficient to prevent
    single-column color flicker, while retaining short consonant transitions.
    Label uncertain unvoiced/noisy/breath-like regions as evidence only; do not
    promise breath classification.
15. Do not run speaker embeddings per analysis hop, add a third-party model,
    upload audio, alter Whisper/VAD output or add word labels in this slice.
    Speaker-specific highlighting and word-timestamp overlays are separate
    future candidates that require their own quality, privacy, license,
    resource and subtitle-truth gates under `$taption-speech-ai`.

#### Analysis, cache and lifecycle architecture

16. Extend or factor the current `AudioWaveformSpeechExtractor` path so one PCM
    buffer can feed waveform peaks, current speech detection and every enabled
    detail accumulator. When a detail mode is already selected at project open,
    do not create a second `AVAssetReader` pass. When the user first enables
    detail after the existing waveform pass has completed and no detail cache
    exists, one shared on-demand detail pass is allowed; never perform separate
    full-file reads for spectrogram, flux, RMS and Voice State.
17. Keep the feature demand-driven. Do not retain a full-file PCM copy or a
    whole-media floating-point spectrogram matrix. Stream windows through
    Accelerate/vDSP or an equivalent first-party path, quantize display-ready
    Mel energy, and write bounded time tiles. A practical starting tile is four
    seconds at the 10 ms base hop; derive coarser time levels by deterministic
    pooling so zoomed-out rendering does not scan every base column.
18. Version and key the cache by stable media identity, analysis schema and
    signal parameters, including sample-rate/channel conversion that affects
    output. Reuse the repository's existing media/cache identity where valid.
    Cache hits must not decode audio again; media replacement or schema change
    must invalidate only the affected detail data. Use bounded RAM, bounded
    disk storage and the existing eviction/resource policy rather than an
    unbounded feature-specific cache.
19. Run analysis outside the main actor with explicit progress, cancellation
    and stale-result rejection. Cooperate with
    `BackgroundAnalysisInteractionGate` and `AdaptiveResourceGovernor`: yield
    or pause during touch, drag, pinch and other protected interaction; handle
    project close/switch, task expiration, memory pressure and thermal changes;
    never publish tiles belonging to the previously open media.
20. Publish cache and analysis state through one owner. Mode toggles, scene
    remounts and project reopen must not create duplicate jobs. Partial tiles
    may be persisted and resumed only if their schema/media identity is exact;
    a cancellation must leave a valid cache prefix or remove the incomplete
    artifact atomically.

#### Timeline rendering architecture

21. Start from `WaveformPanelView`, `TimelineViewportCanvas`,
    `TimelineTrackHostView` and `TimelineWaveformGPUScene`; choose the smallest
    design that lets one coordinated retained/GPU surface draw visible detail
    without adding five independently rebuilding full-width SwiftUI trees.
    Upload only visible spectrogram tiles plus a small adjacent prefetch margin.
    Draw RMS, accepted onset markers and Voice State from bounded visible-range
    buffers or GPU instances.
22. Pan, pinch, playback and drag may change transforms, visible tile selection
    and uniforms; they must not rerun FFT/RMS/VAD, decode source audio, rebuild
    the whole cache or allocate a whole-media texture. Keep texture reuse and
    upload counts measurable. Missing/evicted tiles fall back to the existing
    waveform and progressive empty detail ground, never a frozen timeline.
23. Preserve the existing high-resolution waveform and exact layer order in
    idle, playback, touch, drag, release and zoom. The retained/Metal and Canvas
    fallback presentations must use the same analysis revision, geometry,
    colors and visibility policy; an interaction must not silently remove
    Speech Detail, substitute a blurred bitmap or lower waveform resolution.
24. Keep the detail visualization below selection, subtitle text, clip borders,
    trim handles and other interactive chrome. It must not acquire subtitle or
    clip gesture ownership, alter hit targets, or add document/undo/save work.
    Theme colors must come from palette roles and remain legible in every
    supported Canvas/theme polarity.

#### Incremental delivery

25. Deliver Preview 1 as the complete demand-driven analysis/cache path plus
    Mel Spectrogram, Spectral Flux Onset Markers, RMS Energy Envelope and the
    existing Waveform behind the default-Off setting. Establish frame alignment,
    progressive fill, central expansion and Standard-mode parity before adding
    the bottom strip.
26. Deliver Preview 2 by adding the thin Voice State Strip, final proportional
    tuning and compact iPhone resource/layout tuning. Do not hide performance
    debt from Preview 1 by lowering waveform quality or deferring visible
    updates. Keep speaker embedding and semantic word-boundary work out of both
    previews.
27. Each preview must be a reviewable checkpoint in the isolated Draft PR.
    Store generated signal dumps, comparison screenshots, recordings and
    benchmarks under `ios/Reports/`, never under `docs/`. The owner may accept,
    revise or discard the experiment without changing `main`.

#### Focused proof and acceptance gates

28. Add deterministic signal tests for silence, an impulse, tone start/stop,
    chirp, low-energy voiced speech, unvoiced consonant-like noise, breath-like
    noise, music/noise contamination, stereo downmix and multiple input sample
    rates. Synthetic inputs are valid for DSP math and cache determinism only;
    they cannot establish editing usefulness or device performance.
29. Add exact alignment tests that map known PCM events through the shared
    audio/video mapper into early, middle and late project frames, including
    nonzero audio start, trim/in-out mapping and long-duration drift. Verify the
    same frame-to-X result for spectrogram columns, flux markers, RMS points,
    waveform samples, Voice State, playhead and subtitle boundaries.
30. Add focused tests for cache key/version invalidation, cold generation, warm
    reuse, partial cancellation, project switch, duplicate-job prevention,
    bounded tile/LOD selection and stale-result rejection. Verify `Standard`
    schedules no detail analysis and produces the same waveform data and layout
    as the pre-feature baseline.
31. Add layout/presentation proof for the `50/50` upward/downward expansion,
    final layer order, proportional tokens, mode persistence, theme colors,
    localization/accessibility and iPad/iPhone compact bounds. Confirm ruler,
    waveform center, subtitle lane/segment height, hit targets and time mapping
    do not change unexpectedly across mode switches and scene remounts.
32. Under `$taption-validate-change`, compare feature-Off, cold-On and warm-On
    runs on the same revision and the owner's representative long real-media,
    real-subtitle project. Record first-detail-visible latency, full-detail
    completion, cache bytes/hit provenance, decode count, FFT/tile work, CPU,
    peak RSS, thermal state, memory-pressure response, cancellation and offline
    behavior. Keep the current `4.167 ms` synchronous input budget and physical
    visible-presentation budget as separate gates; analysis must not enter the
    input callback.
33. On supported physical iPad and iPhone hardware, record playback, scrub,
    ruler/trackpad drag, subtitle move/trim, pinch/zoom, edit-mode entry/exit,
    keyboard-present layouts, mode toggling, background/foreground and reopen.
    Judge video, ruler, all enabled audio layers, fixed-center playhead, clips,
    subtitle blocks/text, editor, selection and highlights at one exact project
    frame. A build, simulator result, static screenshot, one GPU timing number
    or missing-media fixture cannot close this item.
34. Reject the candidate if it changes Standard-mode behavior/cost, causes
    full-file reanalysis during interaction, produces accumulating time drift,
    freezes/hides/stretches a required timeline surface, loses GPU/fallback
    parity, creates unbounded cache/RSS growth, mislabels signal evidence as
    words/speakers, or changes project/export/subtitle truth. Merge remains an
    explicit owner decision after visual-usefulness and resource gates pass.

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

## P2 — product ideas, not scheduled

### Pexels stock-video search and clip import — IDEA

- Add an optional Pexels video search/import surface to the existing
  single-video-track editor. Support manual queries and caption-derived keyword
  suggestions, orientation/size/duration filters, preview candidates, explicit
  user selection, download progress/cancel, and import of the selected asset as
  an ordinary local clip. Do not add automatic background insertion,
  picture-in-picture, or multi-track behavior under this item.
- Keep the network service separate from editor and project truth. Do not ship a
  shared Pexels credential inside the app; use an owner-approved credential or
  proxy design. Persist the Pexels video ID, source and creator URLs, creator
  name, selected file variant, and source/license metadata with imported media;
  show the required Pexels link and credit, and recheck current API terms and
  rate limits before implementation.
- Pexels search/import must not depend on Claude or another generative service.
  Optional AI query generation or candidate ranking is a later independent
  scope requiring explicit owner approval, privacy/cost review, and user
  confirmation.

## Owner batch 2026-08-04 — EXECUTING (owner said `실행`)

Progress (uncommitted, this shift): items 1, 4, 5, 6 SOURCE COMPLETE and item
7's monitor fix applied; focused-test proof pending because the iOS 26.5
simulator platform image was purged mid-shift (re-downloading). Items 2, 3, 8
remain to implement. Physical observation for all items remains with the
owner.

1. Silence-segment subtitle-editor rows: remove the "Row" / "Cap" labels; add
   a red "+" button before "x". "+" converts the current silence segment into
   a subtitle segment identically in the subtitle editor and the subtitle
   segments lane, reusing the existing "New Subtitle" placeholder function
   that deletes the placeholder text when editing begins.
2. Accent-theme overhaul: review the currently applied palettes and replace
   all of them with a more premium set across dark, white and split. Use 15
   total colors; three main colors (default: black, white, gold) must apply.
   The remaining five dark and five white themes use F1 team signature colors
   as their signature accents, and each theme's indicator swatch shows its
   team signature color. White themes never use pure white. Dedup with
   "Accent-theme warm-neutral hierarchy" above.
3. System -> Learning popup menu has a different design from the other popup
   menus; unify it with the shared popup design.
4. Bottom "Project" -> Open Project must present as a bottom-up popup with the
   same style as "CANVAS". Dedup with "Bottom-menu Project popup Canvas visual
   parity" above.
5. Subtitle-segment arrows: add a slight corner rounding to the angular parts.
6. Bottom menu "Voice": the special buttons and the menu overlap when pressed;
   remove the overlap.
7. Settings -> System -> Log upload: iCloud upload that previously worked now
   fails. Diagnose and fix.
8. "캐싱 더 많이 빠르게 하자" — more caching, faster. Execute via the
   existing "Adaptive retained-page capacity and I/O throughput — PLANNED"
   item below, which already owns the scope (adaptive 5–10 viewport retained
   pages, directional refill, coalesced I/O) and the acceptance gates
   (4.167 ms input p95 / 8.333 ms presentation p95, byte-capped, pressure
   contraction). Dedup against that item; do not invent a second cache
   policy.
9. Commercial-grade UI polish (owner approved the concept mockup,
   2026-08-04): (a) surface hierarchy — replace blue-tinted navy surfaces
   with the three-step deep-neutral ramp already carried by the Obsidian
   Gold palette; panels separate by brightness step, not borders;
   (b) accent restraint — the theme accent appears only on playhead,
   selection, the play control and the active bottom-menu tab; waveform
   drops to a desaturated steel tone so subtitle content leads;
   (c) typography hierarchy — timecodes go monospaced, UI labels sit on
   one small metric, subtitle body one step larger; use the shared
   metrics owners (TaptionTypographyMetrics), never raw size literals
   (the soft-visual-system scan forbids them); (d) component unification —
   transport buttons grouped into one floating pill, bottom menu items as
   quiet text buttons with an accent underline on the active tab.
   Preserve every interaction contract, hit target, and accessibility
   identifier; iPad/iPhone behavior stays equivalent.
10. iPhone portrait layout restructure (owner approved the concept mockup
    and feature map, 2026-08-04 "승인"): the timeline becomes the direct
    scrub/pinch surface and the large touchpad is removed; navigation and
    tool actions merge into one floating pill (jump/step/play plus subtitle
    scissors, clip scissors, pencil, merge, repeat); the subtitle list
    becomes a drag-up bottom sheet (search, count, red "+", "x" preserved;
    collapsed state shows the current row); the bottom bar becomes a tab
    bar (파일·음성·챕터·자막·자동 + 더보기 holding 영상 분석·설정·도움말·
    저장 and the former hamburger items); zoom +/- · window seconds · %
    render inline under the timeline; volume becomes a video-corner toggle;
    persistent status text becomes transient toasts. Every current feature
    must remain reachable (owner-confirmed mapping in the session record);
    keep iPad public behavior untouched and phase the interaction changes
    so frame accuracy and gesture contracts hold.

## Acceptance

- Current source and current-session evidence outrank historical material.
- Build/install/readback does not prove user-visible behavior.
- Physical installs with changed app code follow `$taption-release-version`.
