# Editor and timeline boundaries

In-place clip reorder, touch widget, transitions, hidden clips, undo/redo, signed time editing, silence segments and playback rate. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

## Clean-room edit command boundary (`PIRE827B02`)

- `Packages/TaptionCoreEngine/EditingCommands/TaptionEditingCommandPlanner.swift`
  owns a UI-free, independently authored adapter over the existing
  `NLESingleVideoTrackEngine`. It accepts an immutable generation/revision
  snapshot and a bounded batch of existing typed NLE commands, then returns a
  zero-mutation proposal with exact affected, created, removed and frame-shifted
  clip IDs and before/after frame ranges.
- A proposal is valid only for the exact source generation, revision, frame
  rate and clip snapshot from which it was planned. Stale, locked, malformed,
  over-budget, repeated-target or unsupported work rejects atomically without
  returning a partial result. Applying a proposal only yields an immutable
  accepted snapshot and matching receipt; the app's existing edit bridge still
  owns one document publication, one Undo entry and one save transaction.
- The contract contains only a bounded local Codable envelope and a
  revision-checked frame-capture coordinator. It contains no prompt, agent
  session, persistence, HTTP, external transfer, media decoder, UIKit or
  SwiftUI. MCP, App Intents and Mac companion surfaces may decode the same
  envelope but remain separate adapters. No Pireel source, schema, prompt,
  test, asset or AGPL dependency may enter the repository or built artifact.
- `ContentViewModel+NLECommandPlanner.swift` accepts an exact proposal only
  against the current document identity, rebuilds app clip metadata, publishes
  clips/subtitles/speech ranges once, registers one Undo/autosave transaction
  and schedules one player rebuild. Save/reopen/export and visible capture are
  physical verification gates rather than additional document owners.
- Focused proof starts with `TaptionEditingCommandPlannerTests` for deterministic
  dry runs, stale and locked rejection, operation/repetition budgets, no-op and
  exact receipt identity. App integration is not admitted until one Undo/save
  transaction and preview/apply parity are independently proven.

## In-place clip reorder boundary (`LAYDRG1205`)

`LAYDRG1205` (owner decision 2026-12-05; unreachable Clip Edit mode removed in
391): a held clip body reorders in place. `NLEClipStripView+InPlaceReorder.swift`
owns the gesture, `Core/Engine/Policy/NLEClipInPlaceReorderPolicy.swift` owns
the slot and edge-scroll decisions, and `ContentView` opens the reorder session
below directly. Lift, live preview, one commit on release, no-op on return and
cancel on interruption follow `docs/product_behavior/TIMELINE_LAYERS_DESIGN.md`.

Stable clip IDs and source-owned subtitle words/VAD are the prepared ownership
data; only affected ranges are reprojected. Navigation never implicitly
reorders; confirm remains the only durable document/Undo/save transaction.
Missing word alignment must preserve original text rather than clone it across
preview slices.

`SubtitleTimelineClipEditTopology` carries each visible row's canonical source
subtitle ID, including many split rows owned by one original subtitle. Live
packets require exactly one mapping for every visible row and reject missing
or extra mapping keys before fanout. The map does not itself authorize editing
the source document; session row input routing remains a separate connection.

The prepared Clip Edit waveform API uses `TimelineClipEditFrameMap` for the
canonical-cache source domain and destination frame spans. A single retained
host in `DetailedWaveformView.swift`, mounted above the ordinary GPU/Canvas
waveform band by `TimelineViewportCanvas.swift`, owns transient pixels. It does
not write project data or decode media. Session-entry preparation, cache
provenance, production publication and the confirm/cache-ready handoff must be
completed before activation.

`TimelineClipSurfaceHostView.swift` consumes the same transient frame map for
retained clip geometry, titles and arrows. It retains the entry frame domain
against stale clock snapshots, restores it on cancellation, and keeps the
final placement visible until the committed clip spans are acknowledged by
the normal snapshot path. This consumer does not activate the unfinished
session producer or mutate canonical clip/subtitle data.

Clip-body taps use selection-only `onSelectNLEClipForScrub` before the existing
shared scrub publishes the touched frame. Edge controls retain clip-start
navigation. Normal and landscape waveform focus callbacks must not independently
seek while the shared scrub owns the same input. The coordinator consumes both
root and live scrub positions while stopped, without seeking back; playback
keeps interaction selection stable. Its single explicit navigation
targets reach the mounted filmstrip scroll driver synchronously; SwiftUI scroll
position is reconciliation, with its existing fallback used before native mount.

- `UI/Release/Features/ClipReorderMode/` (`ClipReorderModeCoordinator.swift`,
  `ClipReorderSessionSupport.swift`) owns the transient reorder session
  coordinator, interruption handling and the `begin -> preview -> confirm/cancel`
  lifecycle (the old thumbnail panel, touchpad lane and footer were removed).
- `Packages/TaptionCoreEngine/NLE/NLEClipEditSessionPolicy.swift` owns UI-free
  stable-ID selection, permutation, staged deletion, neighboring focus,
  exact-boundary subtitle slicing, transition-removal requests, reset/cancel
  and the final immutable diff. `NLEClipReorderModePolicy.swift` remains its
  allocation-aware permutation primitive. Neither imports UI frameworks,
  decodes media or mutates a project.
- `Core/Engine/NLE/NLEClipReorderModeEngineAdapter.swift` is the app-facing
  conversion seam. It forwards packaged snapshots and revision-checked moves
  without duplicating permutation policy. `ClipReorderModeCoordinator.swift`
  publishes the package snapshot and observes exact model navigation without
  seeking back. `Core/Common/Project/NLESubtitleTrimSync.swift` owns
  source-word/VAD split reconciliation at the app seam.
- `ContentViewModel+NLEClipReorderMode.swift` converts a confirmed session diff
  into the existing single-video-track NLE result. The ordinary immediate clip
  deletion route is unchanged. Each accepted selection, drop or staged delete publishes
  its thumbnail permutation before the input callback returns; a scene-shared
  display-refresh consumer coalesces pending document work to the newest order
  and publishes the matching clip/subtitle/waveform preview at most once per
  display frame. Clip slot layout, visible/source-structured subtitle ownership
  and VAD range ownership are prepared at mode entry, so the live consumer does
  not repeat durable-command validation, source projection or range-by-clip
  scans. Player-composition rebuilding never runs in the pointer path and
  occurs once when the drag settles. A staged delete slices boundary-crossing
  subtitles in the transient snapshot, removes only the deleted interval and
  ripples right survivors while keeping distinct surviving slices. Confirm registers
  document, Undo and unsaved state exactly once; cancel restores the source
  snapshot without history or persistence side effects. Autosave,
  project/subtitle writers and media/third-party exporters reject the transient
  preview until confirm or cancel, including a save that suspended before mode
  entry. A same-document clip or subtitle mutation that does not match the
  coordinator's expected revision is preserved while the transient permutation
  is projected back to the source clip order, then the mode is cancelled. A
  replaced document likewise never receives the old snapshot.
- `NLEClipStripView.swift` and `NLEClipStripView+InPlaceReorder.swift` handle
  clip-body selection/seek and the 0.4-second hold-to-reorder gesture in place.
- Canonical clip order, source ranges, source identity, subtitle projection and
  save/reopen continue through the existing NLE engine, subtitle projection and
  `FinalierProjectStore`. `NLEClipEditProjectionCache` is the UI-free,
  frame-only immutable runtime value: it validates one canonical clip/subtitle
  topology and precomputes stable clip slots plus source-local subtitle pieces
  for linear reorder materialization. `AISSProjectNLEClipEditCacheStore` owns its
  rebuildable asset in the project's derived cache directory
  (`Caches/Finalier/<projectID>`, never inside the package), including schema,
  the `.finalier` generation binding, rational FPS, source/runtime identity,
  bounded decode, SHA-256 readback and payload-first/manifest-last atomic publication.
  Missing, stale, corrupt or interrupted assets are cache misses; canonical
  project open remains authoritative and the last valid project generation is
  never deleted. `ContentViewModel+NLEProgressiveClipAnalysis.swift` prepares
  one cache only after the final cut-analysis edit batch, never for progressive
  boundaries; `ContentViewModel+FCPXMLSave.swift` persists it only after the
  matching canonical save, and project open hydrates it after canonical arrays
  have been validated. AV media, proxies, thumbnails and UI state never enter
  this asset.
- During a drag, pointer updates mutate only the stable-ID permutation and
  publish the live slot order synchronously. The scene display tick consumes
  only the newest order through the prebuilt clip layout; subtitle and VAD
  plans remain untouched until release. It must not call the durable package
  `confirm`, scan every subtitle by every clip, refresh the canonical timeline
  cache, rebuild AVComposition, write Undo or save. Subtitle/VAD materialization
  and at most one player rebuild happen on release; Confirm remains the single
  document/Undo/save transaction.
- Focused proof starts with `NLEClipInPlaceReorderPolicyTests`, package
  session/permutation/slicing and adversarial cache-projection tests,
  project-cache round-trip/corruption/interruption tests, `ClipReorderModeCoordinatorTests`,
  one-transaction `ContentViewModel` tests and physical iPad hold-drag,
  edge-scroll, cancel, confirm and save/reopen verification.

## Subtitle move-mode boundary

- `UI/Release/Features/SubtitleMoveMode/SubtitleMoveModeCoordinator.swift`
  owns the transient sibling-button chord state, mode entry/exit/cancel
  lifecycle and accelerated directional preview schedule. It owns no project
  data or document mutation.
- `UX/Release/SubtitleFrameTrackGestureManager+Move.swift` remains the live
  frame/reorder owner: current-playhead real-subtitle targeting, terminal-slot
  activation at the first/last cue midpoint, the existing `.segmentReorder`
  live frame preview and one-release commit. The app bridge supplies the
  immutable subtitle and playhead snapshot for each callback; the existing
  release path applies one document, Undo and save transaction, and
  `TimelineInteractionCallbacks.onCommitSubtitleMoveToFrame` owns the exact
  final navigation to the canonical moved-subtitle start.
- `TrackpadSpecialTouchAreaView.swift`, `VideoTimelinePanels.swift` and
  `TimelineLandscapeEditingFrameControls.swift` own special-area presentation
  and route normal single-button actions versus consumed chord presses. Text
  editing navigation remains on the existing keyboard route.
- Focused proof starts with coordinator chord/acceleration/cancel tests,
  special-area source-contract tests, and the existing subtitle gesture and
  input-callback visibility tests; physical iPad portrait/landscape proof is
  required for entry, preview, exit and interruption.

## Clip transition boundary

- `TaptionCoreEngine/NLE/NLEClipTransition.swift` owns the public ordered clip
  pair, exact frame duration, open raw-value effect/audio identities,
  adjacent-transition budget, overlap projection and deterministic frame
  rounding. Known values remain source-compatible (`.dissolve`, `.none`,
  `.equalPower`). Unknown nonempty identities must decode and round-trip, but
  project as a hard cut with no audio effect until the app catalog supports
  them. It is UI-free and does not mutate a project.
- `TaptionCoreEngine/NLE/NLEClipTransitionDetails.swift` owns the versioned,
  pair-keyed extension record for exact frames before and after the semantic
  edit point plus open effect-parameter values. The frozen legacy transition
  value remains unchanged; a project without a details record derives the
  original centered split (`duration / 2`, then remainder), while unknown
  detail versions, parameter keys and values round-trip without becoming an
  executable effect. The package validates that the two side lengths sum to
  the transition duration before any app consumer may use the record.
- `TaptionCoreEngine/NLE/` owns the UI-free effect definition for every public
  transition kind (13 known effects): stable identity, video blend strategy,
  timeline mask, effect descriptors/parameter validation, A/B render-strategy
  requests and standard interchange identity.
  `TaptionCoreEngine/NLE/NLETransitionVideoFramePlan.swift` owns the single
  per-frame video definition (discrete progress, easing, mask fields, luma
  key, layer placement, blur radius relative to the short side) consumed by
  every renderer and the picker artwork.
  `Core/Engine/NLE/NLEClipTransitionEffectCatalog.swift` owns the
  evidence-graded Final Cut Pro mapping table. App adapters convert those
  immutable values into AVFoundation, SwiftUI and FCPXML operations without
  maintaining a second effect switch. Adding a public kind is incomplete until
  the package registry, editor label, renderer materializer, interchange
  mapping and focused tests all compile and pass.
- `UI/Release/Features/ClipTransition/NLEClipTransitionCoordinator.swift` owns
  transition revision, projection snapshot, subtitle-adjustment state and every
  draft/session/preview/resize lifetime. `ClipTransitionEditor.swift` owns the
  popup presentation values and view. `ContentViewModel` is only the main-actor
  bridge: draft duration, effect and audio choice publish synchronously at the
  edit point while playback remains paused and the preview-loop range remains
  empty; document, Undo and save state change once on Apply. Async media
  availability may publish only while both the session ID and topology revision
  still match.
- `EditorCanvasView.swift` owns mutually exclusive clip/transition selection.
  `NLEClipStripView.swift`, `WaveformPanelView.swift` and
  `SubtitleFrameTrackView.swift` own the hard-cut add handle, the full
  clip-height 50% effect mask, the centered property-only transition handle
  and clearance from adjacent clip-trim arrows; they project an accepted
  overlap as a dimmed independent dissolve segment whose upper and lower lanes
  share one normalized green bowtie mask and center glyph. It exposes no direct
  duration handles or resize gesture. A hard-cut handle selects the boundary
  and immediately opens a new draft; an applied segment only selects it and the
  special touch-widget properties button is the sole existing-transition edit
  entry. The popup scrim follows Cancel while its card consumes interior taps.
  `ContentViewModel+NLEClipTransition.swift` rebuilds paused preview composition
  during a property draft and commits document, Undo and save state once on
  Apply.
- `Core/Engine/NLE/NLEClipTransitionEngineAdapter.swift` derives ephemeral
  start/edit/end snap candidates from an immutable projection. They are
  deduplicated with hard cuts taking tie priority, refresh whenever a transition
  changes and never become cut handles or persisted cut metadata.
  `NLEClipTransitionProjectionSnapshot` caches exactly one projection for a
  topology revision, transition revision and input fingerprint; clip, subtitle,
  waveform, ruler, playhead, preview and export consumers must share it, and a
  changed input invalidates it synchronously.
- `Core/Engine/NLE/NLEClipTransitionSubtitleProjector.swift` owns the pure
  canonical subtitle restore/reprojection operation. It preserves cue count,
  UUID, text and metadata. Add and property resize use the same frame-native
  paired-boundary operation as the `I` command so the adjacent subtitle seam
  equals the newly projected dissolve center. Canonical timing snapshots remain
  backward compatible and active transitions replay in timeline order, making
  multi-transition deletion order independent and restoring exact signed frame
  boundaries when all are removed.
- `Core/Release/Media/NLEMultisourceTransitionRenderPlan.swift` owns the
  immutable UI-free A/B placement, projection and output-duration plan.
  `NLEMultisourceCompositionBuilder.swift` materializes that plan through the
  catalog-selected video and audio strategy. The current dissolve uses
  discrete endpoint opacity (`i / (N - 1)`, with imported one-frame
  transitions at 50/50) and optional equal-power audio mix used by both playback
  and export. It also stretches one hidden terminal source frame so a subtitle
  tail can extend the asset while a layer-free instruction and absent audio
  render that interval black and silent. Preview and export must consume the
  same immutable build product rather than reconstructing timing independently.
- `Core/Release/Media/NLETransitionVideoCompositor.swift` owns pixel
  materialization for transition strategies that cannot be expressed by
  opacity, crop and affine AVFoundation layer instructions. It consumes only
  the immutable package effect descriptor, validated details record and two
  source frames; menu preview, player and flattened export route through the
  same renderer. It owns no document state, decoding cache, UI timing,
  persistence or effect defaults, and interruption or unsupported pixel-format
  input fails closed to the package hard-cut strategy.
- External project formats without native transition storage must render that
  same immutable A/B build through
  `BurnedSubtitleVideoExportRenderer.prepareAndRenderFlattenedVideo`. The video
  is flattened at the current canvas/export settings while subtitles remain a
  separate editable track in the external package.
- `FinalierProjectDocuments.swift` and `FinalierProjectStore.swift` own the
  managed-project package records. `Core/Release/Export/NLEClipTransitionFCPXMLCodec.swift` owns stable
  transition resource allocation, exact known-effect import matching, export
  emission and unsupported fallback. `FinalCutProjectExport` and
  `FinalCutProjectImport` consume the codec rather than hard-coding dissolve
  names. Missing transition data decodes as an empty list. Unsupported imported
  effects remain hard cuts and are reported at the presentation boundary; the
  codec counts Cross Dissolve substitutes on export and
  `ContentViewModel+ExportThirdParty.swift` reports that count.
- `ContentViewModel+NLEClipTransition.swift` composes feature-owned snapshots,
  routes paused rebuilds and applies one explicit result transaction. It does
  not own transition math, draft state, render planning, codec registration or
  persistence schema.
- A transition belongs to one ordered adjacent clip pair. Reorder separation
  or reversal removes it only in the final confirmed transaction. Trimming
  revalidates the affected transition without freeze frames or implicit source
  extension. Clip slicing is unavailable inside the half-open overlap and
  available again at its end frame; erasing there removes the transition first.
  Source FPS and frame truth remain exact.
- Focused proof starts with `NLEClipTransitionTests`, public/binary API contract
  tests, effect-catalog, projection-snapshot, composition-builder and project
  round-trip tests, ContentViewModel transaction tests, FCPXML import/export
  tests, then physical preview, trim and reorder verification.

## Circular editor touch arbitration boundary

- `TaptionCoreEngine/Interaction/` owns UI-free touch-widget behavior,
  timer-free gesture runtime state and video-canvas snap;
  `TaptionCoreEngine/Frame/PackagedTimelineFrameXTransform.swift` owns the
  frame-to-content X mapping; `TaptionCoreEngine/Presentation/` owns
  global-canvas and touch-widget/control-rail geometry and pure presentation
  state. App compatibility wrappers are forwarding-only; app side-effect
  adapters own UIKit sampling/recognizers, target-frame registration,
  suppression clocks, runtime flags, timers/display links, AVPlayer/audio,
  drawing/caches, marker identity, SwiftUI publication, logging, persistence,
  document mutations and haptic emission.
- `TaptionCoreEngine/Interaction/CircularTouchTargetResolver.swift` owns the
  UI-free decision for one circular touch footprint against registered stable
  target rectangles. It selects exactly one enabled target by greatest
  intersection area, then higher explicit z-order and finally stable identifier
  order. Empty or invalid input selects nothing.
- App input adapters own native touch sampling, the 30pt visual footprint,
  global-to-local coordinate conversion and the registered target rectangles.
  Only the winning target receives begin/update/end; mutation, haptics,
  accessibility and drawing remain with their existing owners. Competing
  editor controls must not additionally run native point-only hit selection.
- Resolution is deterministic, bounded and O(n) over the adapter's prefiltered
  candidate set. Package performance tests cover dense competing targets and
  keep worst-case synchronous arbitration below 4.167ms on the release
  validation lane.

## Signed subtitle-time editing boundary

- `SubtitleTimeEditing.swift` owns signed integer-frame parsing and display.
  `TouchWidgetPopupViews.swift` owns the draft controls and publishes each field
  or stepper change immediately; `EditorCanvasView+Popups.swift` presents the
  editor through the same global host, primary size and safe-area policy as
  Settings and routes Cancel back to the original snapshot.
- `ContentViewModel+SubtitleSegmentEdit.swift` owns one frame-native draft
  calculation. A whole-segment move uses one equal signed delta; explicit
  previous/following choices select which neighboring real cues receive that
  delta, while a duration-only edit changes the selected cue only. The shipped
  defaults are previous off and following on. Without either direction selected,
  overlap and out-of-video ranges remain admissible when the cue is at least one
  frame. Apply registers document, Undo and save once; preview never mutates
  document truth.
- `TaptionTimelineFiller.swift` owns canonical source-less leading and trailing
  black/silent filler clips, their stable identities, project FPS/canvas size and
  the pure overflow/translation plan. They are not `AISSProjectMappedClip`
  source media, have no URL/audio/transition, and are persisted separately in
  the Taption FCPXML asset state, timeline frame sidecar and autosave snapshot.
  A leading extension translates every timeline-anchored media clip, subtitle,
  marker, cut candidate and VAD range exactly once; a trailing extension changes
  only the canonical tail. `SubtitleEditHistory` restores the aggregate result as
  one Undo/Redo entry.
- `NLEMultisourceCompositionBuilder.swift` materializes filler ranges as empty
  video-composition instructions over the project canvas and empty audio ranges,
  producing black frames and silence in player and flattened exports. The
  interoperable FCPXML spine continues to contain source media only; Taption's
  validated project assets own exact filler restoration on reopen.
- `AISSProjectTimelineFrameSidecarStore.swift` stores signed subtitle frames in
  backward-compatible schema v2. Schema v1 and missing sidecars retain their
  prior nonnegative decode behavior. Playback, burn-in and external formats
  clip only the portion before frame zero and omit cues ending at or before
  zero. External subtitle timestamps remain valid from zero.

## Video-canvas draft and Undo boundary

- `VideoPlayerPanelView.swift`, `VideoPlayerPanelOverlays.swift` and
  `EditorCanvasView+PrimaryPanelWidgets.swift` own transient canvas input.
  Resolution, aspect, fit/fill, combined/axis scale and position buttons commit
  one transaction per tap; sliders, pan and zoom preview every input frame and
  commit once on release.
- `ContentViewModel+Settings.swift` publishes the complete
  `VideoCanvasDisplaySettings` value atomically. `SubtitleEditHistory.swift`
  stores optional before/after canvas snapshots so Undo/Redo restores the whole
  setting set together, while legacy history records decode without them.
  Reset is one atomic input that selects source resolution, source aspect ratio
  and fit, clears conflicting custom values and records one Undo entry.
- `CANVENC1201`: `positionX`/`positionY` are fractions of the canvas frame
  (+Y down), stored as `position_x_ratio`/`position_y_ratio` and the
  `positionXRatio`/`positionYRatio` Codable keys, so the same project places
  the picture identically on iPad, iPhone and in the exported file.
  `VideoCanvasDisplayLayout.positionOffset` is the one conversion; the preview
  drag converts finger points through it and
  `BurnedSubtitleVideoExportRenderer.transformedSourceFrame` applies it in
  render pixels, flipping Y only at the Core Image boundary. Positions saved by
  earlier builds (container points under the old keys) decode as centred;
  scale, fit, size and aspect keep their values.

## Translation-text Undo entry (`BYOA1204P3`)

- `SubtitleEditHistory.swift` stores an optional `SubtitleTranslationTextEdit`
  on an entry with an empty subtitle splice; older persisted histories decode
  without it. Undo returns it reversed, Redo as recorded.
- `ContentViewModel+SubtitleEdit.swift` registers it
  (`registerSubtitleTranslationTextEdit`) and, on Undo/Redo, hands it to the
  translation owner instead of reassigning `subtitles`: reassigning advances
  the source revision and would make the track stale. Owner and rules:
  [`speech-analysis.md`](speech-analysis.md) "Subtitle translation-track
  ownership".

## Undo/Redo navigation boundary

- `SubtitleEditHistory.swift` owns an optional navigation anchor on each history
  entry: the edit frame, its FPS and the selected subtitle ID. Undo, Redo and
  composition folding retain that anchor; later transport navigation cannot
  replace it. Older persisted histories decode without the optional field.
- `SubtitleEditHistoryFocusResolver.swift` resolves the restored subtitle,
  silence, marker or clip range. Removed items focus their former position;
  global presentation edits use the recorded location. Legacy subtitle/clip/
  marker entries derive a target from their actual changes, while a legacy
  global entry without location metadata retains the current frame.
- `ContentViewModel+SubtitleEdit.swift` applies that result after canonical
  document and source-overlay restoration. Its shared Undo/Redo callback seeks
  and publishes the live playback position synchronously, then gives the editor
  selection and any NLE player rebuild the same target. Navigation never creates
  another history entry or changes source FPS, subtitle timing or keyboard mode.

## Persisted silence-segment editing boundary

- `TaptionCoreEngine/SubtitleEditing/SubtitleSegmentInteractionPolicy.swift`
  owns the public, UI-free body/boundary hold, silence-inclusive insertion and
  frame-native reorder calculations, return-to-source release decision,
  trim/split/merge ranges, shared-seam ownership, outside-dismiss lifecycle and
  palette-free highlight role. `SubtitleOverwriteSweepPolicy.swift` owns the
  sorted-once overwrite index, incremental crossing state, end-only proposal
  and real-row revision. `SubtitleBoundaryAdjustment`, `SubtitleSegmentIndexing`
  and `SubtitleSegmentInteractionEngineAdapter` are app-model forwarding
  adapters. A silence
  segment is an independent ordered item with a stable UUID and frame duration;
  adjacent silence segments do not merge implicitly.
- `SubtitleFrameTrackGestureManager` owns one transient reorder or boundary
  session. A body move captures the physical pointer X and the exact touched
  frame offset once, then recomputes the target from that same anchor through
  direction reversals, zoom, viewport movement and edge scrolling. Every
  affected real or silence row is published in the retained live delta on each
  input sample, and the document bridge commits that result once on release or
  restores it on cancellation.
- `TimelineInteractionStateStore` owns the one shared
  `SubtitleFrameTrackGestureManager` used by the timeline lane and Special
  transport controls. A body hold pins the moving subtitle midpoint to the
  playhead; a Special `<<` or `>>` hold asks that same manager for one canonical
  neighbor move every `0.5 s`. `VideoTransportButton` owns only press/repeat
  (`repeatTask`, cancelled on release, playback change and interruption), the
  `0.5 s` scissors mode-toggle hold (`0.32 s` for other long presses) and the
  `1 s` widget-reposition hold (`WidgetRepositionHoldModifier` through
  `repositionLongPressAction`, attached only to `<<`/`>>`; its release never
  toggles playback). The manager publishes each preview immediately and
  routes one existing subtitle-move commit on release; no transport-hold state
  is persisted independently.
- Stored silence gives way to subtitles (SEGEDT1130). A subtitle edit never
  leaves a stored silence row under a subtitle: the silence row is trimmed to
  the room between its neighbouring subtitles and removed when less than
  0.1 s is left (`updatingTiming(start:end:)` would pad it back over the
  subtitle); the derived timeline shows the hole as silence.
  `SubtitleTimelineRows.fittingStoredSilenceRows` and
  `storedSilenceRowSurvives` own the rule. Callers: boundary release
  (`SubtitleBoundaryAdjustment.adjustedRows`; the direct commit paths in
  `ContentViewModel+SubtitleDrag.swift` return nil so the full path runs), the
  detached diamond (`resizeStoredSilenceRows`, which also lets the touching
  silence row follow a retreating edge), merge and the time popup. A typed time
  that reaches into another subtitle is still committed as typed and warned.
  Overlap detection ignores contact under `SubtitleTimelineRows.overlapTolerance`
  (1 µs). Proof: `SubtitleBasicEditInvariantSweepTests`.
- Silence row shrink is a local trim (SILSHR1130, owner 2026-11-30). Dragging a
  silence row's edge inward trims that row only; neighbours keep their frames
  and the derived timeline shows the freed frames as a new silence row.
  Expansion still ripples and two adjacent silence rows still share their seam
  (`resolvedSilenceBoundaryAdjustment`, `silenceShrinkIsLocalTrim`). The lane's
  gap overlay leaves the strips under a silence row's arrows unclaimed
  (`gapArrowPassThroughRects`). Proof: `SilenceRowShrinkLocalTrimTests`.
- Silence rows get the same arrow touch targets as subtitles (SILARW1205).
  `SubtitleSegmentArrowVisibilityPolicy.interactiveArrowVisibilityByID`
  resolves a silence row by the subtitle width rule; that result mounts the
  row's arrow handles and opens the overlay's arrow strips. Diamonds stay
  with real subtitles. Proof: `SubtitleSegmentArrowVisibilityPolicyTests`.
- `AISSProjectTimelineFrameSidecarStore` owns native-project persistence of
  silence UUID, order and frame range. Canonical SRT/FCPXML remains real-cue
  truth and therefore omits silence rows while retaining the moved cue timing.
- `ContentViewModel+SubtitleDrag.swift`, `ContentViewModel+TimelineFrameSidecars.swift`
  and `ContentViewModel+SourceSubtitleStructure.swift` are bridges only: they
  materialize the completed frame result, preserve silence through source-cue
  reprojection and route it to the existing project transaction.
- Focused proof starts at `ContentViewModelDragTransactionTests`,
  `SubtitleFrameTrackGestureManagerTests`, `SubtitleTimelineRowsTests`,
  `SubtitleUnsavedChangeStateTests` and
  `AISSProjectTimelineFrameSidecarStoreTests`, plus the physical timeline lane.

## Touch-widget trackpad behavior boundary

- `TaptionCoreEngine/Interaction/TouchWidgetTrackpadBehavior.swift` owns the
  UI-free tap history, pan direction, held-double-tap shuttle and
  subtitle/clip-boundary crossing decisions. The sibling gesture, input,
  routing and runtime-state files own all other timer-free touch-widget
  classification and state transitions; app compatibility policies must
  forward those decisions instead of reimplementing them.
- `TimelineTrackpadTouchSurface.swift` samples UIKit touches only.
  It forwards the final measured pinch magnification without classifying
  release speed or direction. `TimelineTrackpadView.swift` coordinates
  existing zoom and playhead owners, while `TrackpadShuttleController.swift`
  emits the selected haptic effect. `TimelineTrackpadGestureSuppression` keeps
  the app clock and mutable suppression state, and `TrackpadFrameDetentPolicy`
  keeps the runtime flag and persisted setting; neither creates a second pure
  gesture or frame-mapping policy.
- Canonical frame, subtitle and clip mutations remain with their existing
  document owners. The trackpad package has no mutable project state or
  persistence and cannot commit a gesture more than once.

## Playback speed slider boundary (`SPDSLD1205`)

- Holding Play for one second shows or hides the playback speed slider, paused
  or playing (`PlaybackRateStore.isSliderPresented`). Only the main footer
  transport passes a placement; edit-mode transports show none. It replaced
  the hare/tortoise search-mode picker (`PLAYRT1129`, owner 2026-12-05).
- `PlaybackRateStore.shared` owns the session-only speed (a launch starts at
  1x). `VideoPlaybackUXController` subscribes to it, sets the player's
  `defaultRate` and live rate, and keeps speech pitch (every player item uses the
  spectral algorithm, which covers the whole range).
- `PlaybackSpeedSliderPolicy` owns the stops (0.1x to 4.0x, 40 equal steps) and
  the touch mapping: the right end is always the fastest. The slider never
  reads `invertsTrackpadDirection` or the layout direction.
  `PlaybackSpeedSliderLayoutPolicy` owns where it sits.
- `PlaybackSpeedSliderOverlay` draws from the editor canvas root above the
  trackpad; its whole card takes the touch, so a finger on it never scrubs.
- The held-double-tap fast search and the stationary-hold slow search on the
  trackpad keep their own mode store. Both follow Settings: direction from
  `invertsTrackpadDirection` (the same signed function as panning), fast-search
  top speed from `fastSearchMaximumRate`, and slow-search speed from the
  "Detail Search Rate" (`TrackpadPreciseScrubRatePolicy.selectedModeRate`
  reads the configured rate; no extra multiplier).

## Clip body release boundary (`WAVJMP1129`)

- The clip body in `NLEClipStripView` is a `Button` with a high-priority tap
  and a simultaneous body pan. `NLEClipBodyButtonActionPolicy` stops the Button
  action from running its select-and-seek-to-clip-start route while a body pan
  is active or within 0.5 s of its release; a plain activation (VoiceOver)
  keeps it. Releasing a drag therefore leaves the playhead where the drag put
  it.
- One drag on a clip body has one frame owner. The waveform canvas scrub
  (`.waveformDrag`) claims `NLEClipBodyDragOwnership` while it holds a touch;
  a clip body pan that starts during that claim yields for its whole gesture.
  A touch inside a clip exclusion rect never reaches the canvas, so the clip
  pan owns it alone.
- A `.waveformDrag` scrub anchors on the live model frame
  (`liveScrubAnchorFrame`), never on the coordinator's last SwiftUI layout.

## Hidden-clip stored and drawn timeline boundary (`FEAT-027`)

Hiding a clip never removes it. The clip keeps its stored frames and carries
`isDeleted` (`timeline.json` key `is_deleted`, see `project-storage.md`).

- **Two timelines.** The stored timeline (with hidden clips) is what the edit
  engine, the document, undo and the `.finalier` package read. The drawn
  timeline is the stored one with hidden spans collapsed; the strip, canvas,
  playback composition, waveform peaks and user exports read it.
  `NLETimelineDisplay` is the only owner of the projection and delegates the
  arithmetic to the kit's `FinalierTimelineMapping`: `projectedClips`,
  `projectedSubtitles`, `projectedSpeechRanges`, `hiddenMarkers`, and the
  inverse `storedClips(fromDrawn:tombstones:)`. Only hidden spans collapse; a
  gap between visible clips keeps its width.
- **Never hand a drawn clip to the edit engine.** It would see no holes and
  close the user's hides for good. The view model exposes the drawn set as
  `nleTimelineDrawnClips`/`nleTimelineDrawnTotalFrames` and the waveform reads
  `nleWaveformTimelineClips`; source-peak hydration keeps the stored clips.
- **Engine.** `NLESingleVideoTrackCommand.markDeleted`/`restore` change
  visibility only. Direct moves across holes are rejected. A cut or trim must
  target a visible clip. The last visible clip cannot be hidden.
- **Retained trim (`TRIM1230B1`).** Edge drags opt into `retainingTrimmedFootage`
  on the single video track. A shortened slice keeps its source range in a
  deleted clip with an engine-generated `trimmed-<UUID>` identifier. Extending
  the edge consumes the adjacent slice first. Existing manual hides still
  collapse to restore markers. No new package field is required.
  `NLETimelineDisplay.trimClock` derives `NLETrimClock` from that subset of
  stored clips. `WaveformPanelView` hatches those spans and `TimelineRulerRenderDataCache`
  places ticks from the compact clock. A joining frame ends the preceding
  interval on the left and starts the next interval on the right.
  `TimelineViewportCanvas` and `TimelineRenderClock` use the same mapping
  while paused and playing. Expanded pixel positions never set project
  duration or enter playback, caption times or export.
- **Clip links (`LINK1230B1`).** `NLEClipLinkLayout` resolves one stored
  interval per visible video clip, including its retained edges. A cut belongs
  to the following clip. The exclusive end belongs to the preceding frame.
  A clip move translates a contained interval once. Cross-clip captions keep
  the word and split policy. Subtitle attachments follow their cue.
  `NLEClipLinks` owns the optional `clip_links` field in the timeline, including
  trim ownership, playback pins and the original intervals or payloads needed
  to restore clipped decorations. Omission keeps legacy files unchanged.
  `ContentViewModel+NLEClipLinks` coordinates a single history entry with
  `SubtitleEditHistory`. A reorder preview stays in `DecorCoordinator` until
  commit or cancel. Only the visible decoration document is rendered.
  `NLEClipLinksPanel` owns reference and offset controls and selection guides.
  View geometry uses the trim clock only for drawing and hit testing.
- **Subtitles.** A hidden clip takes its subtitles with it (owner decision): a
  row inside the hole is dropped from the drawn list, never slid onto surviving
  footage. `correctedSubtitlesForCurrentFPS()` is drawn (exports, user SRT);
  `correctedStoredSubtitlesForCurrentFPS()` is the only list that may be
  written back or saved to the package and crash-recovery backup
  (`DrawnSubtitleDomainSourceContractTests`).
- **Strip writes are translated.** The strip speaks drawn frames and every
  write is a stored frame: boundary drag, segment move, selection move and the
  segment commit plan go through the anchored `storedStripFrame(_:anchoredAt:storedAnchor:)`;
  silence rows resolve through `storedStripRow(_:)`; boundary-alignment gestures
  search with `storedPlayheadFrame`. A bare point inverse at a join stretches a
  row across the hole.
- **Composition length** is the drawn clip total minus accepted transition
  overlaps, maxed with filler, plus only the subtitle tail that hangs past the
  picture (`nlePlaybackMinimumTimelineFrames`). `waveformSpeechRanges` stays
  stored; the strip paints `waveformSpeechRangesOnDrawnTimeline`.
- **Restore.** A chip at each collapse point (`hiddenMarkers`) restores the
  earliest clip hidden there, one undo entry per tap; both editor routes pass
  the markers to the strip. A settled, unstretched retained page is placed by
  its viewport `bounds.origin` (`TimelineRetainedSettledPlacementPolicy`), not a
  transform on the hosting view, so accessibility frames match the pixels.
- **Diagnosis.** For "a tap on the timeline did nothing", read
  `nle_scrub_touch_captured_diag` first: it records the touch point, the
  exclusion rects held and whether the point was inside them.
- Proof: `NLETimelineDisplayTests`, `NLESingleVideoTrackEngineDeletedClipTests`,
  `NLEClipStripDrawnTimelineTests`,
  `ContentViewModelTests+PlaybackCompositionLength.swift`,
  `HiddenClipMarkerRestoreUITests` (device). Open gates: `ACTION_ITEMS.md`
  `PV-010`.

## Timeline handle drag interruption boundary (`REVPERF117`)

- SwiftUI resets a gesture's `@GestureState` on lift and on system
  cancellation (Control Center, app switch, call, a competing gesture) but runs
  `.onEnded` only for the lift. The playhead handle, ruler marker, cut boundary
  and subtitle arrow/diamond handles therefore watch their `@GestureState`
  reset: a reset that still finds the view holding drag state is an
  interruption (`TimelineHandleGestureInterruptionPolicy`).
- Recovery closes the drag like a lift minus any commit of a split, delete or
  move: an open playhead scrub ends once at its last presented frame, a
  cancelled slice never commits, the parent drag flags return to rest, and the
  next touch starts fresh. Recovery also runs when the playhead, arrow/diamond, ruler marker or
  cut boundary view disappears mid-drag.
- Proof: the policy tests next to `TimelineHandleGestureInterruptionPolicy`.
  The four cancel scenarios and the `@GestureState` reset assumption are open
  device gates (`ACTION_ITEMS.md`); simulator evidence does not close them.
