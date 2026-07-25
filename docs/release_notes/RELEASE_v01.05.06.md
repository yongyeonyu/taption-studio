# Taption 01.05.06 (538)

- Release app version: `01.05.06`
- Document version: `01.05.06-ios`
- App build number: `538`

## Source-domain subtitles go live for new projects

- Projects created from now on carry a structure marker; for them the
  timeline subtitle lane is a pure projection of source-domain subtitles
  through the clip list. Lengthening a clip brings back the text an earlier
  cut removed, and an entry the user edited keeps the edit while untouched
  spans show the source. Legacy projects are unchanged.
- A subtitle file the user opened is the truth for the ranges it covers;
  automatic recognition fills only what the file left uncovered, runs
  visible ranges first, and continues through the remainder during idle time,
  yielding to touch and pausing under thermal pressure, low power or
  backgrounding. An interrupted pass resumes without re-transcribing a frame.
- Domains and overlays persist in the project bundle with the same staged,
  fail-closed asset contract the waveform uses, and hydrate in the background
  at open.
- Every subtitle edit converts to source-frame overlay revisions through one
  seam — text, timing, split, merge, delete, add and speaker — and undo
  restores the overlay tables before reprojecting, landing on identical
  values.

## The playhead grip rises on an exact boundary

- With the playhead exactly on a clip boundary — where the boundary-jump
  buttons place it — the red grip refused to rise: clip actions tested the
  strict interior of a clip, so the exact boundary frame failed and the
  delete-arm branch was unreachable. Availability now also accepts a joinable
  boundary frame equal to the playhead frame, radius zero.
- The merge-X hit carve-out was proven innocent by geometry: the carved
  rectangle and the grip's touch rectangle sit 31 points apart on normal
  layouts and only intersect on compact ones, where the carve is correct.
- Touch routing now logs once per gesture with the availability flags, so a
  silent failure can be classified from a device log.

## A 240Hz interaction budget

- The drag frame budget is now `max(240Hz target, display rate)` rather than
  the display rate alone. Deriving it from the panel would return 8.333ms on a
  120Hz iPad and lose the tightening on the only hardware that matters, so the
  explicit target sets the floor and a faster panel may only tighten it.
- Logs carry the budget source and target, so a row proves its own derivation.
  A separate display-frame figure remains for gates that mean the panel could
  not present in time.

## Drawing no longer pauses mid-gesture

- Lifting one finger of a two-finger gesture reset the mode and re-ran initial
  arbitration on a sequence already under way. That branch emits no visual
  callback, so the timeline stopped drawing for up to 0.18s while the finger
  kept moving — matching the 155ms gap measured on device.
- Continuation now resolves at 1.5pt of real movement and the time-based
  automatic playhead lock is gone, which also stops a resting finger from
  grabbing the playhead as a pinch ends. Two-finger arbitration is unchanged.
- Intent locking reads the furthest coalesced sample instead of only the last
  actual touch, so the same physical gesture locks one delivery cycle earlier.
- A main-actor stall probe, armed only during a gesture, attributes each
  blocked run-loop pass to an instrumented scope or reports it unattributed
  rather than blaming a neighbour.

## The merge X stays on its own boundary

- Editing one clip removed the X from unrelated boundaries. The display gate
  identified a boundary by its timeline frame, which any earlier ripple moves,
  and hid the control when the lists disagreed for a single render pass. It
  now joins on clip identity and defers to the planner when it cannot decide.
- The cut-lineage fallback compares lineage roots instead of raw name
  prefixes, so cutting the same clip twice no longer makes a contiguous seam
  ineligible.

## Source-domain subtitles (foundation)

- Subtitles gain the split the waveform already has: raw entries in source
  frames with persistent identity, plus an overlay of user revisions. An
  entry the user edited keeps the edit; an untouched span shows the source, so
  lengthening a clip can bring back text an earlier cut removed.
- The domain records which ranges have been recognized, so an absence inside a
  covered range means silence while an absence outside it means not yet
  transcribed.
- This release adds the layer and its projection rules only; no user-visible
  behaviour changes yet.

## Editing decodes the waveform at most once per source

- Waveform peaks now belong to the source rather than the timeline. A bundle
  asset keeps full-length peaks per source, so trimming, cutting, joining,
  lengthening and undo all slice the adjusted range out of stored peaks.
- Previously coverage grew only to the current cut range, so a lengthen asking
  for frames outside it re-decoded the composition — 28.5 seconds, repeatedly.
- A coverage-class miss restores the asset, or extracts the whole source once
  and persists it; that decode is the last one for that media. Whole-source
  extraction costs about 1.7% more than the composition extraction it replaces.
- Project open hydrates the asset in the background, so the first edit of a
  session already assembles instead of decoding.
- Identity, retime, grid and multi-track mismatches still fall back to
  extraction, and the asset is written only when coverage is complete.
- Adds about 0.65 MB per source to the project bundle.

## Lengthening from the left edge

- The left handle and arrow now extend a clip into its preceding source
  material immediately, without shortening first, and stop exactly at the
  source start. The clip's timeline start stays pinned and following clips
  ripple, mirroring the right edge.
- Leading room was measured as the preceding gap, which is always zero in a
  gapless timeline, so every outward drag was refused and the long-press merge
  kept the gesture. It is now measured from the source material the commit
  actually clamps to.

## Placeholders no longer leak into visible text

- Catalog entries without Korean text are machine-translated at runtime, and
  the translator rendered `{value1}` as `{값1}`, which broke substitution and
  cached the result. Tokens are now masked before translation and restored
  after; a mismatch falls back to English and is never cached.
- The auto-subtitle model name, the marker popup and the playhead long-press
  popup carry authored Korean, so they no longer reach the translator.

## Cut-boundary merge control

- The merge X appears only where the two clips are the original cut untouched:
  same source instance, source frames exactly contiguous, timeline contiguous
  and the same frame rate.
- The playhead handle's touch rectangle covered the button. Where a mergeable
  boundary falls inside it, the button's area is subtracted from the handle's
  hit shape, leaving scrub and slice behaviour unchanged everywhere else.

## Subtitle style panel

- The icon alignment row now appears only on the speaker tab.

## Clip length editing without a waveform re-decode

- Stores waveform peaks against Photos-backed media, which previously could
  not produce a source identity at all: identity resolved only through a file
  URL, and a Photos clip's address is a `ph://` identifier. Projects opened
  from their bundle in 98 ms and then discarded that on the first trim,
  re-decoding for roughly 33 seconds on every clip adjustment.
- Photos identity is the asset's local identifier plus media frame count,
  duration and normalized frame rate, so a different asset, length or frame
  rate falls back to extraction rather than reusing another source's peaks.
- Widens two downstream gates that would still have rejected the reuse: the
  peak-count check compared a count derived from the decoded composition
  against a frame-exact timeline duration, which disagree by a frame or two by
  construction, and the retime check treated one frame of that same accounting
  as a speed change.
- Records peak count, duration, clip counts and resolved points per second on
  the promotion diagnostic so a single device log locates any remaining gap.

## Lengthening a clip to the end of its source

- Dragging a selected clip's edge outward now extends it while source material
  remains, and stops exactly at the media end. Previously only shortening
  worked, and lengthening became possible only after shortening within the
  same gesture.
- The long-press merge gesture claimed the edge and dropped every later move
  sample; its release condition accepted inward movement only. Arbitration now
  yields to trim whenever material remains on that edge, and the merge
  proposal keeps the gesture only when there is none.
- Reopening an FCPXML project without an aligned sidecar gave each clip its
  own span as the media length, so the app believed no material remained.
  Reconstruction now uses the furthest source out-point proven by sibling
  clips of the same asset as a floor, and an aligned sidecar still wins.
- Lengthening ripples following clips and their subtitles the way shortening
  does, shifting only by the frames actually inserted.
- Rejected trims now always log a reason and the remaining room; their earlier
  silence is what made this undiagnosable from device logs.

## Absolute fixed-center playhead

- Holds the complete playhead — handle and full-height tail — at one shared
  horizontal center X in normal mode and in software/external-keyboard edit
  mode, during playback and every seek, scrub, pan and drag at every zoom
  level.
- Moves ruler, waveform, clip and subtitle lanes together beneath that fixed
  playhead through one retained frame-to-X transform.
- Makes timeline pan a frame navigation: every input frame maps the
  accumulated translation to one exact project frame, previews during the
  gesture and commits the release frame once.
- Feeds subtitle drag edge auto-scroll through the centered frame nudge
  instead of sliding the viewport out from under the pinned playhead.
- Replaces the superseded expectation that the visible playhead follows the
  finger, including the in-app zoom sweep gate that had counted a legacy
  touch-mapped scale as a pass.

## Waveform reuse across cut editing

- Stores waveform peaks against the source media instead of the current cut
  list, so trimming a clip reassembles the timeline waveform from stored
  source peaks rather than decoding the whole composition again.
- Keeps explicit coverage of which peak indices were observed, so an unseen
  span can never be silently rendered as silence.
- Falls back to extraction and logs the reason for a missing source,
  insufficient coverage, retimed clips, multi-track timelines or a grid
  mismatch.
- Fixes the save path that wrote zero peaks and a stale fingerprint when a
  save landed during a composition rebuild, which made the next project open
  fail closed and re-extract.

## Project saving on leaving the app

- Runs the automatic durable project save when the app leaves the foreground
  instead of while editing, so a cut gesture no longer competes with an
  FCPXML write.
- Keeps edit-mode exit and explicit save unchanged.
- Performs the background save under a background-task assertion so a suspend
  cannot interrupt the write.

## Edit-mode entry at every zoom

- Keeps the pencil control enabled at every zoom level; entering below the
  editable detail window zooms to that window first and then enters, so the
  pause and gap-subtitle side effects still run only once editing is possible.

## Speaker recognition, emoji and voice memory

- Adds a Settings switch for speaker recognition, defaulting off, gated at the
  single engine entry so off means no audio decode, no background task and no
  speaker attribute.
- Makes emoji a first-class speaker avatar kind in the avatar library, with
  the validation list derived from the picker list.
- Remembers speaker voices across analyses so a known voice keeps its number,
  with a Forget control in Settings.
- Attribution no longer changes subtitle timing. Analysis previously merged
  adjacent turns into one two-line caption, which extended the kept row's end
  to the absorbed row's end and deleted a row. Speaker analysis now returns the
  same number of rows with identical id, index, start, end and text, and adds
  only the speaker fields. A caption already written on two lines still gains
  per-line speaker assignments, because that is presentation over unchanged
  text.
- The engine remains first-party on-device DSP with no third-party library and
  no downloaded model weights.

## Timeline, Core and UX cleanup

- Removes the playback-follow path with no product caller, whose implementation
  had collapsed to centering while its name claimed the opposite.
- Collapses three byte-identical waveform disk-cache implementations into one
  shared storage type, and the repeated clip-ordering and frame-range
  comparators into single definitions.
- Deletes policies, helpers and constants with no reference outside their own
  tests, including three whole UX policy files.
- Behavior, on-disk cache formats and geometry results are unchanged.

## Non-blocking first drag after long-project open

- Moves exact project waveform file reads, SHA-256 verification, binary decode
  and multi-resolution render-cache preparation off MainActor.
- Waits until the player is ready and timeline interaction has remained idle
  before preparing and publishing the cached waveform.
- Rejects stale asynchronous results by project URL, composition fingerprint,
  player item, generation and waveform request ID.
- Adds a 162,488-peak regression test matching the retained `How-to-Filter...`
  project and makes the physical test fail when its immediate first drag leaves
  the playhead at the saved frame.

## Exact NLE waveform restore and edit-mode benchmark

- Persists a completed project waveform immediately after extraction without
  waiting for a subtitle or clip edit to trigger autosave.
- Keys multi-clip waveform assets by the existing exact clip/source/timeline
  composition signature, so changed cuts, trims, order, source ranges or FPS
  fail closed to a fresh extraction.
- Restores matching project peaks on a detached utility executor after the
  player-ready and interaction-idle gates, then publishes the prepared cache in
  one bounded MainActor apply.
- Adds physical-iPad benchmarks for the exact retained long project in normal,
  software-keyboard edit and real external-keyboard edit modes.

## Selected-clip trim input and gapless preview

- Routes the highlighted clip's actual physical and XCUI touch through one
  selected-edge drag owner after the UIKit scrub layer yields that edge column.
- Keeps a slow shortening drag owned by trim even if it crosses the long-press
  duration; merge ownership remains limited to the lengthening direction.
- Shows leading/trailing trim arrows only on the highlighted clip and opens
  only that clip's scrub pass-through columns in normal, software-keyboard and
  external-keyboard editing layouts.
- Shows the frame-quantized trim destination as a red dashed boundary while
  retaining preview-only gesture state and one model/undo/save commit on
  release.
- Keeps shortening on the existing ripple path so touching subtitles trim,
  following subtitles shift and the next clip remains attached without a gap.

## Wrapped subtitle text and visible manual breaks

- Wraps long subtitle text within each timeline segment using the segment's
  current zoom width and available text-safe area.
- Shows `⏎` only after an explicit subtitle line break in timeline segments,
  subtitle-editor rows and the shared software/external-keyboard edit field.
- Keeps the marker presentation-only so subtitle source text, caret positions,
  frame timing, saved projects and exports remain exact.

## Complete subtitle visibility across zoom levels

- Keeps the retained subtitle render window as an expansion of the requested
  frame range and never lets it shrink a full-timeline overview request.
- Prevents neighboring subtitle boxes and internal text from disappearing
  while only the separately pinned selected subtitle remains visible.
- Keeps selected and active subtitle highlight borders visible in read-only
  overview zooms where per-segment editing bodies are intentionally absent.
- Preserves exact subtitle frames, text, selection, timeline gestures and
  project/export data.

## Edit-only autosave and timing diagnostics

- Starts durable autosave only when subtitle content or timing, subtitle style,
  clip topology, cut boundaries, markers, canvas settings or project settings
  actually differ from the saved baseline.
- Excludes clip selection, playhead movement, playback and timeline navigation
  from autosave eligibility while retaining their existing workspace behavior.
- Records paired `subtitle_autosave_started` and
  `subtitle_autosave_completed` events with one save ID, monotonic start and
  completion times, elapsed milliseconds, result and pending-rerun state.
- Preserves autosave serialization, edit coalescing, exact frame timing and
  durable FCPXML/SRT project output.

## First-drag waveform exclusion

- Marks physical trackpad contact as an active foreground interaction from
  UIKit touch-down through release or cancellation.
- Requires a continuous 750 ms interaction-idle window before starting a cold
  project waveform decode, closing the touch-down/start race.
- Keeps waveform workers paused behind subsequent trackpad gestures so a
  background decode cannot interrupt real-time frame scrubbing.

## Immediate subtitle-editor indexing

- Publishes a lightweight subtitle-editor viewport index during the first
  project-open render so the main actor can accept timeline drag input.
- Moves width-aware CoreText wrapping for the complete subtitle list to a
  user-initiated background core, then atomically installs the exact row index.
- Keeps all subtitle text, row order, selection and exact frame timing intact.

## Immediate interaction after project open

- Removes the managed-project browser overlay without an exit animation before
  publishing a large project's editor graph.
- Starts project application on the next 120 Hz display interval so the
  full-screen browser hit surface cannot consume the first timeline drag.
- Preserves exact project, subtitle, clip, playhead, media and export state.

## Existing-project physical test entry

- Adds a DEBUG/internal-only launch gate that presents the real managed-project
  browser without creating, importing or modifying a test fixture.
- Lets physical XCUI select the preserved owner project directly while avoiding
  the transient SwiftUI menu popover during launch rotation.
- Leaves production release behavior and managed project data unchanged.

## Unified waveform clip highlight

- Makes the full waveform-height clip surface the sole owner of selected and
  unselected clip fills and borders.
- Keeps the filename rail transparent so it no longer divides the waveform
  highlight into separately tinted upper and lower bands.
- Preserves clip labels, selection, trim input, reorder animation and exact
  frame-to-X clip boundaries.

## Project-open responsiveness diagnostics

- Records bounded phase durations for the FCPXML validated-sidecar and canonical
  parsing paths, timeline/settings application, subtitle publication, media
  restoration, persistence and editing-index prewarming.
- Records the first main-actor resume delay plus twelve 16 ms follow-up samples
  to distinguish synchronous project application from immediate rendering or
  player follow-up stalls.
- Keeps diagnostics off the per-frame path and preserves project, subtitle,
  clip, playback and export truth.

## Adaptive cold waveform execution

- Runs cold full-media waveform decode at the adaptive resource governor's
  utility/background priority instead of promoting it to user-initiated work.
- Caps AVAssetReader concurrency to the governor's live worker budget, including
  memory-pressure, thermal, app-activity and interaction reductions.
- Adds cooperative CPU yielding and interaction-gate checks to both parallel
  and serial audio decode loops.
- Preserves exact PTS-anchored waveform peaks, cache identity, frame coverage
  and project/export timing.

## Responsive cold waveform extraction

- Leaves two processor cores available for the editor while a long project's
  cold waveform is decoded in parallel.
- Makes every parallel audio-reader worker pause promptly during timeline
  drag and scrub interaction.
- Extends the player-ready launch grace to protect the first visible frame and
  first timeline gesture before background waveform work starts.
- Preserves exact source-frame coverage, waveform cache output, subtitle and
  clip timing, playback behavior and project/export truth.

## Non-interactive physical XCUITest

- Prevents the canonical connected-iPad runner from invoking host sysdiagnose
  collection and blocking on a terminal `sudo` password after a test run.
- Keeps xcresult, app logs and device logs as the default automated evidence;
  explicit device diagnostics remain available as a separate investigation
  step.

## Immediate project-open interaction

- Keeps subtitle, playhead-snap, playback and clip-frame indexes resident in
  memory before the project shell becomes interactive.
- Defers restored multi-clip waveform decoding until the exact playback
  composition is ready and the current drag or scrub interaction is idle.
- Prevents the 30-minute full-media waveform extraction from competing with
  the first player frame and immediate timeline drag.
- Preserves the utility-priority waveform fallback, exact frame coverage,
  source/project/export timing and memory-pressure safety.

## Symmetric waveform and full-height clip fill

- Renders each waveform magnitude as one continuous column mirrored equally
  above and below the center baseline.
- Extends every clip-segment fill across the complete waveform-lane height,
  removing the former top/bottom inset and rounded fill gaps.
- Preserves exact frame coverage, clip boundaries, timeline interaction and
  cached Canvas rendering.

## Clip trim touch routing

- Extends each clip-edge scrub pass-through column across the complete ruler
  and waveform panel instead of starting below the ruler.
- Fixes current iPad traces where touches landed on the exact clip boundary at
  `y=46` and `y=36.5` but the old exclusion column began at `y=47`, causing the
  timeline scrub overlay to capture both attempts.
- Preserves off-boundary scrubbing, two-finger pan/zoom, preview-only drag state
  and the single model/undo/save commit on release.

## Waveform display

- Uses one cached magnitude per waveform column without changing source peak
  data.
- Preserves the existing visual amplitude, exact frame coverage, VAD overlays,
  clip highlighting and retained playback rendering.
- Keeps silent media coverage visible as a one-physical-pixel baseline through
  the exact final video frame.

## Low-zoom subtitle visibility

- Keeps a cached one-physical-pixel boundary around subtitle segments below the
  interactive editing zoom instead of dropping all per-segment chrome.
- Replaces the separate time-based text overview cutoff with AISS-style
  on-screen-width eligibility: a segment label appears from `44pt`, while
  narrower segments retain their fill and boundary.
- Keeps the existing dense-focus LOD, static raster/surface caches, exact
  frame-to-X mapping and interactive editing threshold.

## Immediate timeline drag after project open

- Keeps direct scrubbing on the local timeline presentation route so a newly
  opened project responds visually from the first drag frame.
- Keeps retained-layer presentation for interpolated playback, preserving the
  fixed-center playhead and high-refresh playback path.
- Preserves the existing one-time model, undo and save commit on gesture
  release.

## FCPXML open/apply ownership

- Replaces the generic `ContentViewModel+ProjectImports.swift` owner with
  `ContentViewModel+FCPXMLProjectOpen.swift` for fast/slow open planning and
  `ContentViewModel+FCPXMLProjectApply.swift` for model/player state application.
- Separates parsing and asset validation from clip, subtitle, marker, settings,
  workspace and playback restoration.
- Preserves byte-for-byte function bodies, fast-path fallback behavior,
  application order, missing-media handling and diagnostics.

## LumaFusion project-open ownership

- Moves LumaFusion archive loading, shared frame-based project application,
  missing-media presentation and diagnostics into
  `ContentViewModel+LumaFusionProjectOpen.swift`.
- Leaves `ContentViewModel+ProjectImports.swift` responsible only for FCPXML
  project planning, loading and state application.
- Preserves security-scope lifetime, clip/subtitle restoration, bundled-media
  detection and success/failure logging.

## AISS project-open ownership

- Moves AISS project state application, file/Photos runtime-media restoration,
  recent-project recording and failure reporting into
  `ContentViewModel+AISSProjectOpen.swift`.
- Leaves `ContentViewModel+ProjectImports.swift` responsible for FCPXML and
  LumaFusion project loading.
- Preserves security-scope lifetime, subtitle-first presentation, metadata and
  timeline application order, editing-runtime prewarming and diagnostics.

## Local project-save ownership

- Moves DEBUG local-project snapshot persistence, save-action cleanup and
  project-name selection into `ContentViewModel+LocalProjectSave.swift`.
- Leaves `ContentViewModel+ProjectImports.swift` responsible for AISS, FCPXML
  and LumaFusion project loading.
- Preserves the DEBUG-only `.aissproj` boundary, subtitle and NLE timeline
  persistence, recent-project recording and post-save cleanup order.

## Photos media-import ownership

- Moves Photos permission preparation, single/batch asset loading, stale-request
  rejection and failure reporting into
  `ContentViewModel+PhotoLibraryMediaImport.swift`.
- Leaves `ContentViewModel+ProjectImports.swift` responsible for local project
  save plus AISS, FCPXML and LumaFusion project loading.
- Preserves identifier ordering, single-selection fallback, partial batch
  diagnostics and the existing user-visible error path.

## Media batch-open ownership

- Moves file and Photos batch draft collection, cancellation and main-actor
  timeline replacement into `ContentViewModel+MediaBatchOpen.swift`.
- Leaves `ContentViewModel+MediaOpen.swift` responsible for single-media entry
  points, selection leases and the shared preview-asset factory.
- Preserves single-item fallback, input ordering, first-clip selection,
  waveform-only attach policy and file/Photos batch diagnostics.

## Loaded-media session ownership

- Moves loaded-media context construction, player preparation, metadata and
  waveform kickoff, attach diagnostics and recent-session recording into
  `ContentViewModel+LoadedMediaSession.swift`.
- Leaves `ContentViewModel+MediaOpen.swift` responsible for file/Photos
  selection, batch loading and the shared preview-asset factory.
- Preserves playback time synchronization and end handling, request-ID stale
  result rejection, waveform-only attach behavior and load finalization order.

## Media metadata ownership

- Moves plain-video and saved-project timeline metadata application into
  `ContentViewModel+MediaMetadata.swift`.
- Leaves `ContentViewModel+MediaOpen.swift` responsible for media selection,
  batch loading and loaded-media session orchestration.
- Preserves source FPS/frame normalization, imported-subtitle correction,
  waveform descriptors, persisted cut candidates and markers, pending NLE
  media application and editing-runtime prewarming.

## Media compatibility-open ownership

- Moves direct file and Photos media compatibility detection, AV1/WebM
  transcode prompting and preview-proxy cache routing into
  `ContentViewModel+MediaCompatibilityOpen.swift`.
- Leaves `ContentViewModel+MediaOpen.swift` responsible for media selection,
  batch loading, metadata application and loaded-media player setup.
- Preserves security-scoped access, concurrent metadata and codec inspection,
  cache hit/miss diagnostics, direct fallback and recursive cached-transcode
  reopen behavior.

## Media cut-boundary prescan ownership

- Moves partial-waveform readiness waiting, low-resolution background cut
  detection, exact-candidate-preserving merge and cancellation into
  `ContentViewModel+MediaCutBoundaryPrescan.swift`.
- Leaves `ContentViewModel+MediaOpen.swift` responsible for media selection,
  metadata application, loaded-media setup and player preparation.
- Preserves resource-governor priority, stale-result rejection, readiness
  latency diagnostics and continued-analysis cancellation semantics.

## NLE timeline media-open ownership

- Moves pending single-media append and batch-media replacement into
  `ContentViewModel+NLETimelineMediaOpen.swift`.
- Moves detached AVComposition input and output payloads beside their consumer
  in `ContentViewModel+NLECompositionRebuild.swift`.
- Leaves `ContentViewModel+NLEMulticlip.swift` responsible only for
  project-timeline replacement, presentation and clip selection.
- Preserves primary-file naming, runtime-asset registration, exact focus,
  rebuild scheduling and automation diagnostics.

## NLE forced editing-fixture ownership

- Moves deterministic environment-driven multiclip splitting and staged
  clip-trim replay into `ContentViewModel+NLEForcedEditingFixture.swift`.
- Leaves `ContentViewModel+NLEMulticlip.swift` responsible for production
  media append/replace, timeline presentation and clip selection.
- Preserves split-frame selection, runtime-asset reconciliation, focus,
  player rebuild, trim adjustment and automation diagnostics.

## NLE progressive clip-analysis ownership

- Moves VAD boundary auto-splitting, progressive subtitle-alignment
  publication, edit-batch lifecycle and fresh-VAD reset into
  `ContentViewModel+NLEProgressiveClipAnalysis.swift`.
- Leaves `ContentViewModel+NLEClipSplitting.swift` responsible only for one
  frame-exact split commit and ignored-split diagnostics.
- Preserves one batch undo/save, pure-split zero-rebuild, existing-boundary
  reconciliation, VAD candidate reset and exact focus-frame behavior.

## NLE cut-boundary subtitle-alignment ownership

- Moves cut-edge subtitle snapping, short-caption merging, long-caption
  conflict recovery and cut-gap closure into
  `ContentViewModel+NLECutBoundarySubtitleAlignment.swift`.
- Keeps the alignment result and entry point module-internal so clip split and
  progressive analysis can share one frame-exact implementation.
- Preserves minimum subtitle duration, speaker separation, selection cleanup
  and subtitle mutation/alignment diagnostics.

## NLE clip-joining and mutation-diagnostics ownership

- Moves selected-clip joins and playhead-adjacent boundary joins into
  `ContentViewModel+NLEClipJoining.swift`.
- Moves the shared subtitle mutation-loss diagnostic into
  `ContentViewModel+NLESubtitleMutationDiagnostics.swift`, eliminating the
  mixed `ContentViewModel+NLEClipOperations.swift` owner.
- Preserves boundary eligibility, selection, subtitle/VAD state, undo/save,
  exact seek, player rebuild and ignored-boundary diagnostics.

## NLE clip merge-proposal ownership

- Moves merge, overwrite and covered-clip deletion proposal commits plus their
  diagnostic field construction into
  `ContentViewModel+NLEClipMergeProposals.swift`.
- Preserves source-aware subtitle/VAD remapping, selection, undo/save, exact
  seek and multisource player rebuild behavior.

## NLE clip-movement ownership

- Moves selected adjacent movement and direct drag/drop reordering into
  `ContentViewModel+NLEClipMovement.swift`.
- Preserves source-aware subtitle/VAD remapping, selection, one undo/save
  commit, exact seek and multisource player rebuild behavior.

## NLE clip-trimming ownership

- Moves selected-clip leading/trailing shorten and lengthen commits, magnetic
  boundary resolution and source-to-timeline frame conversion into
  `ContentViewModel+NLEClipTrimming.swift`.
- Preserves subtitle/VAD ripple, undo registration, exact seek, player rebuild
  and subtitle/cut/playhead/speech-edge snapping.

## NLE timeline range-cleanup ownership

- Moves range-deletion and ripple-trim subtitle/VAD preview, application and
  frame-domain recalculation into
  `ContentViewModel+NLETimelineRangeCleanup.swift`.
- Preserves crossing-range retention, minimum subtitle duration, exact frame
  shifts, VAD snap/merge and selection cleanup.

## NLE clip speech-range mapping ownership

- Moves source-aware VAD remapping across clip reorder, overwrite, merge,
  deletion and length changes into
  `ContentViewModel+NLEClipSpeechRangeMapping.swift`.
- Preserves exact frame-to-time conversion, source identity matching,
  subsegment subtraction and cut-boundary speech-range splitting.

## NLE Photos runtime recovery ownership

- Moves Photos runtime reattachment, project-level stale-identifier fallback,
  recovery routing and source-identity healing into
  `ContentViewModel+NLEPhotoLibraryRuntimeRecovery.swift`.
- Keeps shared player-status, timeline-presentation, source-copy and bounded
  diagnostics support in `ContentViewModel+NLERuntimeMedia.swift`.

## NLE local-source recovery ownership

- Moves stale app-container `Documents` source relocation and coherent
  same-source clip healing into
  `ContentViewModel+NLELocalSourceRecovery.swift`.
- Preserves fail-closed path validation, one resolution per unique source and
  exact source-instance lineage across all healed split clips.

## NLE media identity ownership

- Moves waveform cache fingerprints, split-invariant media-output signatures
  and multisource export identity into
  `ContentViewModel+NLEMediaIdentity.swift`.
- Preserves source/frame/track/file fingerprint sensitivity while keeping a
  proven cut-only split invariant for the zero-rebuild route.

## NLE direct-source playback ownership

- Moves pure-split project-open player preparation, stale composition
  invalidation and direct-source waveform reload into
  `ContentViewModel+NLEDirectSourcePlayback.swift`.
- Preserves asynchronous source preloading, exact seek, restored VAD ranges,
  original-source export and fail-closed source identity checks.

## NLE clip-split media ownership

- Moves the pure-split identity classifier, zero-rebuild media finalization and
  compact waveform cache diagnostics into
  `ContentViewModel+NLEClipSplitMedia.swift`.
- Preserves direct player/waveform reuse for proven pure splits and fail-closed
  composition routing for trim, reorder, gap, overlap and multi-source edits.

## NLE composition rebuild ownership

- Moves request coalescing, detached AVComposition construction and MainActor
  player/waveform application into
  `ContentViewModel+NLECompositionRebuild.swift`.
- Preserves cache readiness checks, generation cancellation, playback request
  continuation, exact seeking and automation diagnostics.

## NLE composition playback ownership

- Moves missing-player playback recovery, AVPlayer readiness probes and
  composition request cleanup into
  `ContentViewModel+NLECompositionPlayback.swift`.
- Preserves request coalescing, stale-generation rejection, selection
  retention and playback startup behavior.

## NLE runtime media registry ownership

- Moves clip runtime-asset mapping, source identity, file URL recovery and
  security-scoped lease lifecycle into
  `ContentViewModel+NLERuntimeMediaRegistry.swift`.
- Preserves Photos reattachment, composition rebuild, clip asset inheritance
  and direct-source playback behavior.

## NLE clip splitting ownership

- Moves clip split, VAD auto-split, progressive analysis batching and
  cut-boundary subtitle alignment into
  `ContentViewModel+NLEClipSplitting.swift`.
- Preserves the existing single-track edit command, speech-range split,
  subtitle snap/merge, undo/save and zero-rebuild media-finalization paths.

## NLE clip deletion ownership

- Moves video-player clip deletion confirmation, commit and diagnostics into
  `ContentViewModel+NLEClipDeletion.swift`.
- Leaves clip mutation planning in `NLESingleVideoTrackEditor` and preserves
  the existing subtitle/speech cleanup, undo, save and player rebuild order.

## Shared frame-to-X transform

- Routes playhead, clip, subtitle, mini-map, retained-surface and
  materialization-window geometry through one allocation-free
  `TimelineFrameXTransform`.
- Replaces the reverse frame lookup's analytic binary search with one O(1)
  scalar conversion while preserving nearest-frame upper ties and explicit
  floor/ceil render boundaries.
- Keeps content offset outside the transform so pan does not invalidate the
  frame map, and preserves exact frame-domain project and export data.

## Direct clip-trim input ownership

- Replaces the selected clip edge's nested SwiftUI drag recognizer with one
  UIKit touch surface, matching the UIKit timeline scrub overlay that yields
  the trim-handle column.
- Uses one shared two-point routing threshold for stationary arm and drag
  preview, preserving frame-quantized preview and one model/undo/save commit
  on release.
- Preserves clip selection, long-press merge, double-tap gap close, edge
  auto-scroll and exact source/project/export frame truth.
- Adds focused policy and source-contract coverage for the direct touch path;
  the physical `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide`
  project remains the final touch-validation candidate.

## Immediate project-open interaction

- Prioritizes the first usable Photos-backed video frame ahead of full-media
  waveform extraction when reopening a saved project.
- Keeps the validated clip/subtitle frame-sidecar fast path synchronous so the
  editor shell and subtitle model become available before background media
  analysis.
- Releases waveform extraction after the project player is ready, with a
  bounded fail-open timeout, then runs waveform decode at utility priority.
- Extends project-open timing traces to native FCPXML projects so shell,
  subtitle, media-attach and deferred-waveform stages are measured for the
  physical `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide` project.

## Fixed-center playback timeline repair

- Keeps the green playhead handle and its full-height tail on one shared center
  X during playback at every zoom level.
- Moves ruler, waveform, clip and subtitle content underneath that fixed
  playhead from the same display-linked frame-to-X transform.
- Keeps direct timeline touch, clip trim and segment movement touch-mapped:
  the visible playhead moves to every requested frame while all editor surfaces
  remain synchronized. Playback-only centering never leaks into manipulation.
- Adds a narrow retained content-translation driver so 120 Hz playback updates
  one horizontal transform rather than rebuilding the full segment tree.
- Preserves exact source FPS, release-frame commits, AVPlayer time ownership and
  the internal launch override used only for regression comparison.
- Advances subtitle-box and subtitle-text materialization every half viewport
  during fixed-center playback, preventing the prepared initial window from
  becoming blank after roughly two screens of a long project.
- Defers that bounded materialization state commit until after the current
  SwiftUI update transaction; synchronous publisher-side commits were rejected
  at runtime and left the initial segment/text window frozen offscreen.
- Uses the bounded materialization anchor—not the intentionally stopped legacy
  interpolating clock—as the retained-spine SwiftUI layout frame, and keeps the
  legacy display link stopped on that path.
- Uses the physical
  `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide` project as the
  long-form playback candidate; every timed cue entering the viewport must keep
  both its segment and internal text.

## Three-angle review repair

- Preserves the surviving frame-domain portion of subtitles and waveform speech
  ranges that cross a deleted clip boundary instead of dropping the entire
  segment.
- Makes clip overwrite recompute source-owned subtitles and register clips,
  subtitles and speech ranges as one undoable edit.
- Moves the retained playhead line to the shared clip-to-subtitle overlay and
  prevents child waveform/subtitle canvases from mounting duplicate hidden
  playhead layers.
- Requires clip performance candidates to pass topology and frame-valid subtitle
  correctness checks, and makes the viewport A/B exercise the product low-zoom
  render-window branch under the 120 Hz p95 budget.
- Labels model-route/display-link and geometry-only benchmark evidence honestly;
  physical touch, CALayer presentation and AVPlayer playback remain separate
  proof surfaces.

## Physical-iPad clip and playhead interaction repair

- Keeps clip trim, selection and scrub-exclusion surfaces available for a
  single clip, so a newly opened one-clip project can adjust its leading and
  trailing length without requiring a cut first.
- Gives a dragged clip a spring-lifted emphasized border and stronger shadow,
  and renders the destination boundary as the same red dashed guide language
  used by subtitle timing movement.
- Replaces the static per-subtitle and lane-local playhead tails with the sole
  shared bridge line from the clip lane through the subtitle body, preserving
  one X projection during touch movement and playback.
- Routes ordinary touch-widget movement through detailed trackpad navigation
  instead of the fit-to-view global-canvas deferral. Subtitle selection now
  changes immediately when the finger crosses a subtitle boundary while
  duplicate frames inside the same subtitle remain publication-free.

## Speaker-recognition ownership cleanup

- Splits the 896-line mixed speaker source into focused acoustic clustering,
  AVFoundation PCM extraction and editable subtitle-assembly owners without
  changing their public types or behavior.
- Moves the 30-minute connected-device speaker plan out of the general video
  analysis runner and records the new ownership in `CODEMAP.md`.
- Consolidates duplicated duration and nominal-FPS loading used by both device
  plans into one metadata helper.

## Repository documentation hygiene

- Removes 24 unreferenced dated run-evidence snapshots from `docs/`; current
  build, test, device and runtime artifacts remain under ignored
  `ios/Reports/`.
- Retains referenced compatibility fixtures and current licensing or release
  inputs, and clarifies that only those machine-readable inputs belong in the
  on-demand documentation tree.

## On-device speaker-recognition quality

- Replaces whole-subtitle acoustic averaging with license-clean, fully
  on-device 1.5-second analysis windows at a 0.5-second hop.
- Selects one to three voice clusters with a deterministic silhouette gate,
  smooths isolated label flips and assigns each subtitle to the speaker with
  the largest accumulated time overlap.
- Anchors cluster numbers to existing editable speaker assignments when
  present, preventing a reanalysis from arbitrarily swapping Speaker 1,
  Speaker 2 and Speaker 3.
- Reimplements the AISS behavior contract in Swift over AVFoundation PCM and
  Taption-owned acoustic features. Taption does not copy or bundle SpeechBrain,
  PyTorch, scikit-learn, VoxCeleb data or downloaded speaker-model weights.
- Keeps analysis local, yields to foreground editing, preserves canonical
  subtitle timing and applies the completed result as one undoable document
  change.
- Adds a dedicated physical-device plan that fails closed unless the staged
  media is about 30 minutes, the paired subtitle file contains exactly 1,000
  cues, progress is observed, every output is assigned to one of at most three
  speakers and the full subtitle timing envelope is preserved.

## Clip editing chrome and keyboard parity

- Gives the selected clip a compact emphasized label rail and shows a precise
  insertion guide while drag-reordering, with one lifted preview and one model
  commit on release.
- Adds commercial-NLE-style external-keyboard commands: Command-B splits at
  the playhead, Option-[ and Option-] trim the selected edge to the playhead,
  and Command-Option-left/right moves the selected clip by one position.
- Routes the modified clip commands through both the global responder and the
  active subtitle text view, so clip editing remains available during external
  keyboard text entry without hijacking normal typing or Delete.
- Keeps the clip strip touch surface active while the software keyboard is
  present and preserves the existing trim, split, move, undo, autosave and
  subtitle-remap engines.
- Updates the editable screen language catalog and shortcut Help entries for
  the new visible and accessibility copy.

## Settled workspace persistence without root rebuilds

- Keeps the live zoom and viewport in the dedicated timeline interaction owner
  and stores their debounced persistence copies without publishing the
  ContentViewModel root.
- Programmatic project-workspace restores still synchronize into the same
  interaction owner, while a settled gesture no longer re-evaluates
  ContentView and EditorCanvasView 200 milliseconds later.
- Reuses one exact rational frame rate while generating all synthetic silence
  rows in a cold timeline cache instead of resolving the same FPS twice per
  gap.

## Main-thread-free diagnostics during 120 Hz editing

- Moves automation-log JSON encoding, rotation checks and file writes off the
  main actor so diagnostics cannot consume a timeline gesture frame.
- Batches up to 16 adjacent records in memory and otherwise flushes within
  250 milliseconds, preserving event order, timestamps and session IDs while
  reducing append syscalls.
- Adds an explicit durability boundary before diagnostics-package export; unit
  and physical proof readers therefore see every record queued before export.
- Replaces two detailed JSON records for every intermediate scrub seek with one
  allocation-free in-memory counter and one bounded release summary. Exact
  release diagnostics remain detailed, ordered and durable.

## Fixed-center playback and direct-touch playhead at every zoom

- Keeps the green handle and full-height tail at the shared center X only while
  AVPlayer playback is active, and moves timeline content underneath through
  the shared frame-to-X transform.
- Maps direct timeline drag to the exact touched frame and moves the visible
  playhead at every zoom-button scale; release commits that exact frame.
- Makes `isPlaybackActive` an explicit fixed-center policy input so scrub,
  trim and segment movement cannot accidentally inherit playback geometry.
- Preserves two-finger pan/zoom, exact release-frame commit and the retained
  display-linked AVPlayer playback path.
- Measures model input to the next display-link callback and labels that
  scheduler metric separately from actual CALayer presentation.
- Extends the connected-iPad model-route gate to every zoom scale in both
  directions: scheduler p95 must stay within `8.333 ms`, direct-touch playhead
  movement must be monotonic and release frames must match exactly.
- Makes the physical D3 runner mirror the shipped touch-down/release scrub
  lifecycle so background analysis yields during measurement exactly as it
  does for a user's timeline drag.
- Separates warm drag latency from the runner-only persisted-model zoom
  synchronization. Product zoom buttons already mutate the timeline-local
  interaction store without invalidating the editor root.

## 120 Hz timeline and dense edit responsiveness

- Makes the connected-iPad-proven retained playhead layer the default for
  scrubbing and playback, avoiding whole-timeline SwiftUI invalidation on every
  display tick while preserving exact release frames and playback motion.
- Isolates pan and zoom interaction state to the timeline widgets that consume
  it, so unrelated player, menu and keyboard surfaces do not re-evaluate during
  timeline gestures.
- Reuses one bounded subtitle edit classification per commit and preserves
  already ordered subtitle arrays instead of rewriting all 1,000 cue indices.
- Commits subtitle split as one array publication and precomputes the dense
  multi-selection move order, snap candidates and cursor boundaries once when
  the drag starts instead of sorting roughly 2,000 timeline rows every tick.
- Keeps split and overwrite commits on bounded replacement ranges, defers
  advisory lint preparation past the release frame, and incrementally updates
  undo, progressive-recognition protection and unsaved markers.
- Reuses unchanged suffix frame projections and ID maps after count-changing
  subtitle edits, and removes duplicate displayed/row lookup dictionaries from
  the derived timeline cache.
- Bounds new overlap detection to the edited neighborhood when the prior
  document was overlap-free, while retaining the full sweep for existing
  conflicts.
- Builds one shared source-interval prefix index per clip lineage, so trim,
  cut, join and reorder do not rescan every preceding same-source clip for
  each subtitle.
- Reuses already ordered clip storage and sorts remapped subtitles in place,
  avoiding redundant array copies on clip edit commit.
- Skips the final subtitle sort when trim, cut or join already emitted rows in
  monotonic timeline order; clip reorder retains the exact existing sort
  fallback.
- Keeps clip-shortening commits off the lengthen-only neighbor/merge proposal
  path, and reuses already ordered same-track clip arrays in planner queries.
- Detects pure same-track clip reorder and maps each owned subtitle slice
  directly from the old clip ID to its new timeline start, bypassing the
  general source-lineage interval index while preserving split semantics.
- Uses the same direct clip-ID placement for stable-order trim/ripple commits,
  so a one-frame trim no longer rebuilds the 300-clip source-space index before
  remapping the 1,000-subtitle fixture.
- Recognizes a single exact split or healed adjacent split as a bounded 1↔2
  source mapping. Cut and join therefore avoid rebuilding the full source-space
  index while ambiguous delete/overwrite topologies retain the general path.
- Indexes clip timeline/source intervals once per edit, caches source FPS
  normalization and reuses one exact rational frame rate for all 1,000 captions.
  Trim, cut, join and move remapping avoids 300-by-1,000 filtering, per-caption
  placement arrays and repeated frame-rate resolution.
- Extends the physical performance matrix with clip trim, cut, join and move
  cases over the 30-minute, 1,000-subtitle and 300-clip fixture.

## Gapless ripple clip trim and reorder

- Shortening or lengthening a selected clip ripples following clips without a
  timeline gap and keeps source-anchored subtitles and reused VAD ranges aligned.
- Supports same-track drag/drop clip reorder and preserves subtitle ownership,
  splitting subtitles that cross clip boundaries at the exact boundary so only
  each clip-owned slice moves with that clip.

## Editable screen language catalog

- Moves menus, buttons, status messages, accessibility copy and Help topics into
  screen-grouped JSON under the repository-root `Language/screens` folder.
- Keeps English and Korean side by side and reserves `jpn`, `spa`, `fra`, `deu`,
  `por`, `hin` and `zho` as editable three-letter language fields.
- Treats `N/A` as an automatic-translation request, never as visible UI: English
  appears immediately and Apple on-device translation is cached by language and
  catalog signature.
- Preserves runtime filename/count/error values with editable placeholders and
  fails the catalog check when a new AppUIStrings, SwiftUI literal or Help entry
  has not been added.

## Validation

- The current `01.04.77 (509)` candidate is installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirms version `01.04.77` and build `509`; its uncommitted source
  parent is main commit `53533b96b61b5b3723106df22f4ff0698e08d3be`.
- Version validation, the generic iOS build and the generic iOS
  `build-for-testing` pass for `01.04.77 (509)`.
- The three physical-iPad FCPXML open/apply selectors were requested once, but
  executed zero test bodies because the locked iPad disabled Development
  Services. They remain unverified, not product passes or failures.
- The preceding `01.04.76 (508)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.76` and build `508`; its uncommitted source
  parent was main commit `ae2d9d5d77cc65d7a82a7a68e63e0565ec701178`.
- The physical-iPad LumaFusion package-reopen selector was requested once, but
  executed zero test bodies because the locked iPad disabled Development
  Services. It remains unverified, not a product pass or failure.
- The preceding `01.04.75 (507)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.75` and build `507`; its uncommitted source
  parent was main commit `4b6b6c225c158f3933d761e526ac16f127063a33`.
- The three physical-iPad AISS project-open selectors were requested once, but
  executed zero test bodies because the locked iPad disabled Development
  Services. They remain unverified, not product passes or failures.
- The preceding `01.04.74 (506)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.74` and build `506`; its uncommitted source
  parent was main commit `828c8225a7abfdf2926a5d3f8f7fc0b14635d6ba`.
- The physical-iPad local project-save ownership suite passes `3/3` with no
  failures or skips. It covers Photos project naming, current NLE timeline
  snapshot persistence and edited NLE timeline save/reopen with composition
  rebuild; the result is
  `ios/Reports/TestResults/local-project-save-owner-ipad-010474.xcresult`.
- The preceding `01.04.73 (505)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.73` and build `505`; its uncommitted source
  parent was main commit `f580061421cc8eaa901012279f57894012d751ab`.
- The seven physical-iPad Photos media-import selectors were requested once,
  but executed zero test bodies because the locked iPad disabled Development
  Services. They remain unverified, not product passes or failures.
- The preceding `01.04.72 (504)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.72` and build `504`; its uncommitted source
  parent was main commit `de28376f9d86233a1f375bac4498982b847af29b`.
- The seven physical-iPad batch-open selectors were requested in three runs,
  but all runs executed zero test bodies because the locked iPad disabled
  Development Services. They remain unverified, not product passes or failures.
- The preceding `01.04.71 (503)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.71` and build `503`; its uncommitted source
  parent was main commit `63163baf167561fa82fcecb7e4dded98c31ef026`.
- The physical-iPad loaded-media session ownership suite passes `8/8` with no
  failures or skips. It covers direct Photos loading, file/Photos waveform-only
  attach, recent mixed-media session recording and disabled/file/Photos player
  preparation; the result is
  `ios/Reports/TestResults/loaded-media-session-owner-ipad-010471-r4.xcresult`.
- Three preceding attempts executed zero test bodies because Xcode reported
  the destination as busy while reconnecting. The final result above is the
  product-test evidence.
- Version validation and the generic iOS build pass for `01.04.71 (503)`.
- The preceding `01.04.70 (502)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.70` and build `502`; its uncommitted source
  parent was main commit `bd7d9adecc9711c01b0c50c2421373f0937da6cb`.
- The physical-iPad media metadata ownership suite passes `6/6` with no
  failures or skips. It covers plain-video NLE append and FPS application,
  Photos source-identity preservation, direct Photos loading and file/Photos
  waveform-only attach behavior; the result is
  `ios/Reports/TestResults/media-metadata-owner-ipad-010470.xcresult`.
- Version validation and the generic iOS build pass for `01.04.70 (502)`.
- The preceding `01.04.69 (501)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.69` and build `501`; its uncommitted source
  parent was main commit `add637217ffa056d7af9494836dc947127af6ada`.
- The physical-iPad media compatibility-open ownership suite passes `6/6`
  with no failures or skips. It covers direct Photos source identity,
  file/Photos waveform-only attach policy, AV1 prompt bypass, preview-proxy
  tier policy and AV1 codec detection; the result is
  `ios/Reports/TestResults/media-compatibility-open-owner-ipad-010469.xcresult`.
- Version validation and the generic iOS build pass for `01.04.69 (501)`.
- The preceding `01.04.68 (500)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.68` and build `500`; its uncommitted source
  parent was main commit `cb5f7cecd4d44cbc19a1f31376284dfad56a58ab`.
- The final physical-iPad media cut-boundary prescan ownership suite passes
  `6/6` with no failures or skips. It covers fail-closed missing media,
  partial-waveform waiter release, explicit clip analysis, exact-boundary
  preservation and file/Photos attach analysis policy; the result is
  `ios/Reports/TestResults/media-cut-boundary-prescan-owner-ipad-010468-r2.xcresult`.
- An earlier selector mix passed its three executable behavior tests but could
  not run three source-inspection tests because an iPad cannot read absolute
  Mac workspace paths. Those are infrastructure/source-access failures, not
  product behavior failures.
- Version validation and the generic iOS build pass for `01.04.68 (500)`.
- The preceding `01.04.67 (499)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.67` and build `499`; its uncommitted source
  parent was main commit `5c978b6bbec19e7babda4d36f29099a9ae5d4519`.
- The physical-iPad timeline media-open ownership suite passes `6/6` with no
  failures or skips. It covers single and batch media open, primary-file
  naming, Photos source identity, project-timeline presentation, planner
  append and multisource composition rebuild; the result is
  `ios/Reports/TestResults/nle-timeline-media-open-owner-ipad-010467.xcresult`.
- Version validation and the generic iOS build pass for `01.04.67 (499)`.
- The preceding `01.04.66 (498)` candidate was installed and launched on the
  connected iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Installed-app
  readback confirmed version `01.04.66` and build `498`; its uncommitted source
  parent was main commit `1b5499f37fd998b6ff93516924ce30e3d5e29b13`.
- The physical-iPad forced editing-fixture ownership suite passes `6/6` with
  no failures or skips. It covers multiclip split, trim availability and
  adjustment, edge-touching subtitle synchronization, staged drag preview and
  one release commit; the result is
  `ios/Reports/TestResults/nle-forced-editing-fixture-owner-ipad-010466.xcresult`.
- Version validation and the generic iOS build pass for `01.04.66 (498)`.
- The preceding `01.04.65 (497)` candidate was installed on the connected
  iPad Pro 12.9-inch (6th generation), iPadOS 26.5.2. Its uncommitted source
  parent was main commit `55feb47fb7206229c79af9b18d346c0a1d1c7e39`.
- The physical-iPad progressive clip-analysis suite passes `6/6` with no
  failures or skips. It covers VAD auto-split, immediate boundary publication,
  existing-boundary realignment, one batch undo, pure-split zero-rebuild and
  single-split VAD preservation; the result is
  `ios/Reports/TestResults/nle-progressive-clip-analysis-ipad-010465.xcresult`.
- The physical-iPad cut-boundary subtitle-alignment suite passes `6/6` with no
  failures or skips. It covers cut snapping, progressive realignment,
  short-gap closure, short-caption merging, long-caption conflict recovery
  and undo; the result is
  `ios/Reports/TestResults/nle-cut-boundary-subtitle-alignment-ipad-010464.xcresult`.
- The physical-iPad clip-joining ownership suite passes `6/6` with no failures
  or skips. It covers selected and playhead-adjacent joins, rejection,
  source-instance lineage, undo/redo and the shared subtitle-mutation
  diagnostic reference; the result is
  `ios/Reports/TestResults/nle-clip-joining-owner-ipad-010463.xcresult`.
- The physical-iPad clip merge-proposal ownership suite passes `6/6` with no
  failures or skips. It covers overwrite, covered-clip deletion, subtitle/VAD
  remapping, undo restoration and merge-proposal eligibility; the result is
  `ios/Reports/TestResults/nle-clip-merge-proposals-owner-ipad-010462.xcresult`.
- The physical-iPad clip-movement ownership suite passes `9/9` with no failures
  or skips. It covers adjacent and multi-index movement, direct drag/drop,
  subtitle/VAD remapping, cross-boundary subtitle splitting, undo restoration
  and movement visual/drop policies; the result is
  `ios/Reports/TestResults/nle-clip-movement-owner-ipad-010461.xcresult`.
- The physical-iPad clip-trimming ownership suite passes `8/8` with no failures
  or skips. It covers leading/trailing shorten and lengthen, subtitle/playhead
  magnetic snap, VAD ripple and undo/redo playhead preservation; the result is
  `ios/Reports/TestResults/nle-clip-trimming-owner-ipad-010460.xcresult`.
- The physical-iPad timeline range-cleanup ownership suite passes `6/6` with
  no failures or skips. It covers clip deletion, crossing subtitle/VAD ranges,
  repeated delete/undo frame stability, leading/trailing ripple trim and VAD
  cleanup; the result is
  `ios/Reports/TestResults/nle-timeline-range-cleanup-owner-ipad-010459.xcresult`.
- The physical-iPad clip speech-range mapping ownership suite passes `7/7`
  with no failures or skips. It covers clip movement, split, leading
  lengthening, overwrite, deletion, merge and undo while preserving VAD
  mapping; the result is
  `ios/Reports/TestResults/nle-clip-speech-range-mapping-owner-ipad-010458.xcresult`.
- The physical-iPad Photos runtime recovery ownership suite passes `8/8` with
  no failures or skips. It covers runtime fan-out, case-sensitive identifiers,
  missing-asset recovery, project-level stale-identifier fallback and pending
  playback continuation; the result is
  `ios/Reports/TestResults/nle-photo-runtime-recovery-owner-ipad-010457.xcresult`.
- The physical-iPad local-source recovery ownership suite passes `10/10` with
  no failures or skips. It covers stale Documents relocation, fail-closed path
  classes, project descriptor recovery and one-resolution healing across 314
  same-source clips; the result is
  `ios/Reports/TestResults/nle-local-source-recovery-owner-ipad-010456.xcresult`.
- The physical-iPad media identity ownership suite passes `17/17` with no
  failures or skips. It covers pure-split output signatures, fail-closed edit
  changes and waveform cache source/timeline fingerprints; the result is
  `ios/Reports/TestResults/nle-media-identity-owner-ipad-010455.xcresult`.
- The physical-iPad direct-source playback ownership suite passes `16/16`
  with no failures or skips. It covers direct player/waveform reuse,
  source-mismatch fallback and saved-project/FCPXML reopen routes; the result
  is
  `ios/Reports/TestResults/nle-direct-source-playback-owner-ipad-010454.xcresult`.
- The physical-iPad clip-split media ownership suite passes `16/16` with no
  failures or skips. It covers classifier true/false cases, zero-rebuild
  player/waveform reuse, direct-source project reopen and fail-closed
  composition fallback; the result is
  `ios/Reports/TestResults/nle-clip-split-media-owner-ipad-010453-r2.xcresult`.
- The physical-iPad composition rebuild ownership suite passes `18/18`
  with no failures or skips. It covers missing-player recovery, in-flight
  request coalescing, ready-composition reuse and all multisource composition
  builder cases; the result is
  `ios/Reports/TestResults/nle-composition-rebuild-owner-ipad-010452-r2.xcresult`.
- Version validation and the generic iOS build pass. The deleted local
  30-minute / 1,000-cue fixture is not present, so its fixture check was not
  rerun. The final playback-only fixed-center, direct-touch,
  render-spine, zoom and project-open policy suite passes `69/69`; its result is
  `ios/Reports/TestResults/playback-only-fixed-center-focused-010443-r3.xcresult`.
- On the exact physical `How-to-Filter` project, the adopted candidate XCUI run
  passes `1/1`. App trace measures project shell/subtitle model at `94 ms`,
  retained subtitle surface at `267 ms`, Photos media attach at `735 ms`,
  AVPlayer ready at `983 ms` and utility waveform start at `1,139 ms`.
  The preceding `01.04.42` AVPlayer-ready time was `13,247 ms`.
- The final-code XCUI reruns execute zero product test bodies because the iPad
  runner times out while enabling Automation Mode. The canonical manifest
  records the selector as `UNKNOWN`; this is separate from the earlier adopted
  `1/1` product pass and from the final app-internal physical benchmarks.
- The exact physical
  `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide` playback selector
  passes `1/1`. Direct inspection of its 9-, 18- and 27-second screenshots
  confirms that the main timeline continues to display subtitle segment boxes
  and their internal text at approximately `01:42`, `01:51` and `02:00`, after
  crossing more than two initial viewport widths. Evidence is
  `ios/Reports/TestResults/how-to-filter-long-playback-ipad-010442.xcresult`
  and
  `ios/Reports/TestResults/how-to-filter-long-playback-ipad-010442-attachments/`.
- The preceding review baseline was tested at commit
  `7e30a8e71eac2af514847147e82e0c55597b8961`. Its version, editable-language
  catalog, local 30-minute / 1,000-cue fixture and generic iOS build checks
  pass. The connected iPad read back
  `01.04.38 (470)`.
- The review-fix focused simulator suite passes `5/5`, including
  deletion-boundary subtitle preservation, clip-overwrite remap/undo and the
  shared retained-playhead owner contract.
- The complete physical-iPad `TaptionTests` run is not fully green:
  `3,562 PASS / 108 FAIL / 1 SKIP` out of 3,671. Many source-inspection tests
  cannot open Mac absolute paths from the iPad sandbox; separate failures
  include cold-cache p95 `8.480 ms`, snapshot permissions, AVFoundation
  `-17913`, keyboard responder behavior and stale shortcut expectations.
- The app-internal full console manifest records `12 PASS / 12 FAIL`.
  `nle_clip_editing_assertions`, `nle_playback`, `editor_workflow` and
  `real_device_full_validation` pass; fixture-dependent codec/basic paths,
  playback start/stop, speaker, STT lifecycle and video-analysis paths remain
  failed.
- The 64-selector XCUI real-touch manifest executes zero product test bodies.
  The iPad test runner fails to initialize with
  `Timed out while enabling automation mode`, so all 64 selectors remain
  `UNKNOWN`, not product passes or failures.
- The final `01.04.51` 30-minute / 1,000-subtitle physical performance plans
  all pass
  their correctness assertions. Global-drag 44-scale worst scheduler p95 is
  `7.630 ms`; subtitle resize/split/overwrite/single-move/three-move p95 values
  are `4.581 / 7.134 / 5.703 / 4.815 / 4.705 ms`; 300-clip
  trim/cut/join/move p95 values are
  `5.582 / 5.850 / 7.197 / 7.157 ms`. All stay within the `8.333 ms`
  p95 budget; slower results do not replace the historical winners in
  `benchmarking.md`.
- Current artifacts are the
  `ios/Reports/TestResults/how-to-filter-project-open-candidate-010443.xcresult`,
  `ios/Reports/Automation/20260724-090311-how-to-filter-open-candidate-010443-*`,
  `ios/Reports/BetaDeviceTest/20260724T-full-global-drag-010443-r3/`,
  `ios/Reports/BetaDeviceTest/20260724T-full-subtitle-010443/`,
  `ios/Reports/BetaDeviceTest/20260724T-full-clip-010443/` and
  `ios/Reports/BetaDeviceTest/20260724T-how-to-filter-project-open-final-010443-r2/`
  paths.

## Earlier validation history

- The final selected physical-iPad regression passes `262/262` tests covering
  clip/subtitle trim and remap, staged clip interaction policy, playback and
  subtitle synchronization, playhead refresh, timeline gestures, keyboard
  routing, speaker diarization and the connected-device test console. The
  result bundle is
  `ios/Reports/FinalOptimizationRegression-iPad-010436.xcresult`.
- The final `01.04.36 (468)` physical `interaction_global_drag_performance`
  plan passes all assertions over the 30-minute / 1,000-subtitle / 300-clip
  fixture on the 120 Hz iPad. All `44/44` zoom-direction scales pass with no
  monotonic, blank-frame or release-frame failures; worst warm p95 is
  `5.17 ms`, worst maximum is `8.25 ms`, and both centered and non-centered
  playback geometry projections advance. This does not prove AVPlayer timebase
  or visible layer presentation. The artifact is
  `ios/Reports/BetaDeviceTest/20260724T-final-global-drag-30m1000-010436/`.
- A separate final XCUI interaction rerun did not execute product test bodies:
  Xcode timed out while enabling iPad automation mode in three attempts,
  including after terminating a stale test process and narrowing to one
  selector. These bundles report zero passed tests and an infrastructure-level
  runner-initialization failure, so they are not counted as product failures
  or passes. The latest bundle is
  `ios/Reports/FinalOptimizationInteraction-Reorder-XCUI-iPad-010436-r3.xcresult`.
- Version, editable-language catalog and generic iOS build validation pass for
  `01.04.36 (468)`.
- Connected-iPad focused speaker and test-console suites pass `40/40` after
  the owner split.
- The refactored physical `speaker_diarization` plan again passes `3/3` over
  the 30-minute / 1,000-cue fixture in 97.67 seconds, producing the identical
  two speakers, 212 two-line dialogues, 788 output rows and exact
  `0.0...1799.7` timing envelope as the pre-refactor run.
- Installed-app readback is `01.04.36 (468)`. Current-session artifacts are
  `ios/Reports/OptimizationStage6-SpeakerRefactor-Focused-iPad-010436.xcresult`
  and
  `ios/Reports/BetaDeviceTest/20260724T-stage6-speaker-refactor-30m1000-010436/`.
- Version, editable-language catalog, 30-minute / 1,000-cue local fixture and
  generic iOS build validation pass for `01.04.35 (467)`.
- Connected-iPad focused speaker and test-console suites pass `40/40` on iPad
  Pro 12.9-inch (6th generation), iPadOS 26.5.2.
- The dedicated physical `speaker_diarization` plan passes all `3/3`
  assertions over the staged 1.74 GB 30-minute video and exactly 1,000 paired
  subtitles. Analysis completes in 100.17 seconds with observed progress,
  assigns every output to speakers `00` or `01`, creates 212 two-line dialogue
  captions and preserves the full `0.0...1799.7` subtitle timing envelope.
- Current-session artifacts are
  `ios/Reports/OptimizationStage5-SpeakerRecognition-Focused-iPad-010435-r2.xcresult`
  and
  `ios/Reports/BetaDeviceTest/20260724T-stage5-speaker-30m1000-010435/`.
- Version validation, the generic iOS build, localization-catalog validation
  and the 30-minute / 1,000-cue local fixture check pass for
  `01.04.34 (466)`.
- Connected-iPad focused tests pass `3/3` for global and active-text-view clip
  shortcuts plus exact keyboard trim/move policy. Separate physical UI tests
  pass `1/1` for drag/drop clip reorder, `1/1` for clip-trim touch while the
  software keyboard owns text focus, and `1/1` for playback advancing the
  visible playhead followed by a durable trackpad drag.
- The `01.04.34 (466)` connected-iPad 30-minute / 1,000-subtitle playback plan
  completes with `status=ok`: the player is ready, playback starts active,
  the frame advances from `0` to `354`, and active-subtitle synchronization
  continues across playback boundaries. The installed app readback is
  `01.04.34 (466)`.
- Current-session artifacts are
  `ios/Reports/OptimizationStage4-ClipUXKeyboard-Focused-iPad-010434.xcresult`,
  `ios/Reports/OptimizationStage4-ClipReorder-XCUI-iPad-010434.xcresult`,
  `ios/Reports/OptimizationStage4-ClipSoftKeyboard-XCUI-iPad-010434-r7.xcresult`,
  `ios/Reports/OptimizationStage4-PlaybackPlayhead-30m1000-XCUI-iPad-010434-r2.xcresult`
  and
  `ios/Reports/BetaDeviceTest/20260724T-stage4-playback-30m1000-010434/`.
- Version validation, the generic iOS build and the 30-minute / 1,000-cue
  local fixture check passed for the preceding `01.04.33 (465)`.
- Connected-iPad focused suites pass `26/26` for frame-time, timeline-row and
  interaction-owner behavior, and `21/21` for timeline-cache splice and cold
  construction behavior. The strict
  `coldThousandCaptionBuildFitsOneFrameOnProMotionDevice()` case passes its
  8.333-millisecond p95 limit on the 120 Hz iPad.
- The separated global-drag physical plan passes in 72.45 seconds with
  `44/44` zoom-button scales passing. Input-to-next-display-link worst p95 is
  7.23 milliseconds and worst maximum is 8.26 milliseconds. Both 0% passes
  remain within one frame (p95 1.61/4.68 milliseconds), and the measured
  ContentView, EditorCanvasView and TimelineViewportCanvas body-evaluation
  count during all 44 drags is zero.
- Every scale keeps monotonic projected playhead movement, exact release-frame
  commit and fixed-center fallback disabled. Centered and non-centered playback
  geometry both advance; AVPlayer timebase is a separate proof surface. The
  installed app readback is `01.04.33 (465)`.
- Current-session artifacts are
  `ios/Reports/OptimizationStage3b-Focused-iPad-010433.xcresult`,
  `ios/Reports/OptimizationStage3b-ColdCache-iPad-010433.xcresult` and
  `ios/Reports/BetaDeviceTest/20260724T-global-drag-ipad-010433/`.
- For the preceding `01.04.32` baseline, version validation, the generic iOS
  build and the local fixture check passed. The fixture contains a 30-minute
  video and exactly 1,000 parsed SRT cues.
- The preceding `01.04.32` connected-iPad focused tests pass `34/34` on iPad Pro 12.9-inch
  (6th generation), iPadOS 26.5.2. The result bundle is
  `ios/Reports/OptimizationStage3-Focused-iPad-010432.xcresult`.
- The preceding `01.04.32` complete 30-minute / 1,000-subtitle / 300-clip physical plan completed in
  766.21 seconds but correctly reports `FAILED`; its current-session evidence
  is under
  `ios/Reports/BetaDeviceTest/20260724T-optimization-ipad-010432/`.
- All 44 model-route zoom steps project the retained playhead monotonically,
  commit the exact release frame, avoid fixed-center fallback and keep
  input-to-next-display-link p95 at or below 8.27 milliseconds. Centered and
  non-centered playback geometry both advance; actual touch, layer presentation
  and AVPlayer timebase remain separate gates. The strict all-scale gate remains open
  because 22 scales contain one maximum-latency spike above 33.33 milliseconds
  (worst 113.68 milliseconds).
- The cold 1,000-subtitle timeline-cache p95 falls from the preceding
  15.21-millisecond device run to 9.89 milliseconds. Normal no-overlap
  detection falls from 4.38 to 0.15 milliseconds, but the complete cold cache
  remains above the 8.333-millisecond frame budget.
- Clip trim, cut, join and move planner-plus-subtitle-remap commit p95 are respectively 7.75,
  8.28, 7.21 and 6.99 milliseconds. The five-minute mixed macro and accelerated
  stream remain open because their display-link p95 values are 221.12 and
  250.81 milliseconds even though their internal edit p95 values are 5.61 and
  5.17 milliseconds. CPU reached roughly one core, RSS stayed below 343 MB and
  thermal state remained nominal.
