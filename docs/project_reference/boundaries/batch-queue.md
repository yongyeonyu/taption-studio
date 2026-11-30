# Batch Caption Queue boundary

`QUE930F258` queue ownership. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

## Batch Caption Queue boundary (`QUE930F258`)

- `BatchCaptionQueueRunCoordinator` owns one revocable
  `BatchCaptionQueueOutputPreparationSession` per Start intent. The session
  reuses immutable cut-input copies only for identical job/item/project proofs;
  prepared file-backed metadata additionally requires the same preparation
  route and current original-file identity. It retains at most 32 entries,
  20,000 prepared cues, 64 assets and 2,048 clips. Photos/composition assets and
  entries beyond the budget use normal preparation. Security access is retained
  independently and released on eviction, cancellation, failure or completion.
  Late preparation cannot repopulate an invalidated session. No cache is
  persisted and `ContentView` only connects the existing adapters. One speculative
  next-file input copy may overlap rendering/delivery; it never opens the
  headless editor or starts decoding/encoding, and is cancelled with its run.
- `CollectionQueueOutputCoordinator` hydrates, renders, verifies and delivers
  each individual file while allowing one next-file input-copy lookahead. Combined output still
  snapshots every child before composition; original protection and delivery
  proofs remain mandatory in both paths.

- The queue coordinator retries a failed generation item automatically once,
  then records terminal failure and advances to the next eligible item. The
  job's optional `automaticRetryCount` and `automaticRetryFailure` retain the
  spent budget and first diagnostic across pause/cold restore; ordinary runner
  checkpoints cannot rewrite them. A coordinator-owned attempt identity rejects
  callbacks from the failed attempt. Cancellation, expiration and resource pause
  retain their existing interruption path. Explicit failed-item retry, edited
  reanalysis or a new settings fingerprint starts a fresh retry budget.

- `BatchCaptionQueueProcessingPolicy.swift` owns confirmed empty-audio/VAD
  admission and unchanged no-speech checkpoint reuse. Only successful VAD and
  verified absence of an audio track skip downstream engines; failure,
  cancellation and unknown state never establish no speech. The item stores
  the optional reason without changing schema-1 compatibility. The processing
  adapter creates captions/project checkpoints, reuses them without a MOV,
  and leaves video encoding/Photos delivery to explicit footer outputs.
  Verified empty-VAD checkpoints survive the presentation reset during media
  reattachment; the adapter requires matching native proofs and source identity.
- The queue coordinator owns transient output-popup visibility. The panel's
  popover binds that state, and `ContentView` blocks editor input while the
  output popup or its folder picker is active. This does not introduce a new
  terminal editing exit or change draft/keyboard retention ownership.

- `BatchCaptionQueueLivePreview.swift` owns transient, read-only foreground
  presentation of the current worker source, timeline and generated captions.
  Item/run and foreground-session identities reject stale publication. It
  synchronizes accepted source identity and waveform peaks/cache/load state;
  caption updates use the worker's synchronous post-cache callback. Worker
  checkpoints retain persistence ownership, and existing foreground edits are
  protected before replacement. The observer owns no recognition task or saved
  document. `BatchCaptionQueueLivePreviewTests` covers callback visibility,
  next-item replacement, waveform/source hydration and late-result rejection.
  Queue workers retain the existing external-power warning plus memory,
  cancellation and expiration gates; heat follows the `THM018` ladder
  (degrade at `.critical`, system pause only after sustained critical, automatic
  resume below `.critical`).
- `BatchCaptionQueueFailureDetail.swift` owns optional per-item phase/stage,
  error domain/code/path and bounded underlying-cause diagnostics. Queue records
  remain schema-1 compatible. The coordinator captures failures before changing
  the phase; the UI localizes presentation without discarding saved diagnostics.

- `Core/Release/Media/CameraProxyVideoAsset.swift` owns the bounded LRF/LRV
  MP4-header check and public AVFoundation MIME option. Media ingest,
  recognition/waveform and native-project runtime asset construction reuse
  it without renaming, copying or reencoding the original source. Other
  formats and existing asset options retain their current behavior.
- `Core/Release/BatchCaptionQueue/BatchCaptionQueueJob.swift` owns the stable
  queue/item values, frozen shared Auto Caption settings, source/access
  references, per-item phases and output proofs. Optional archived completed
  items preserve output reservations and progress samples after card removal
  without changing the native project format or schema-1 recovery contract.
  Optional collection-folder, active-child, original-media and edited-reanalysis
  references preserve compatibility with existing queue records.
  `BatchCaptionQueueImportMetadata.swift` owns the bounded admission-only
  AVAsset property read and cancels its dedicated asset on timeout/cancellation.
  Unresolved preview metadata remain unknown; the processing adapter validates
  exact loaded source timing before analysis/export. This does not mark a
  failed recognition or unreadable source as successful.
  The optional explicit user-edit flag and save timestamp distinguish user
  edits from automatic analysis and reanalysis. Unchanged children remain
  internal checkpoints. `BatchCaptionQueueEditorSession` in the processing
  adapter owns foreground save admission and individual publication; the
  ContentViewModel properties are narrow save/open/catalog bridges. The
  foreground baseline is established after media hydration while input is
  locked; recognition preferences alone do not publish a new individual.
  Document edit admission compares the existing saved timeline baseline.
  The collection store retains a hash-checked user-edit receipt for an interrupted
  parent publication and validates the child's analysis generation on recovery.
  The coordinator preserves these edit fields when a late worker checkpoint
  publishes and restores all group cards when opening a saved group.
  `RecentProjectStore` owns group/individual kinds, stable collection/child
  identities, the bounded recent window and a separate registered collection
  catalog. Opening a registered individual child reattaches its owning group
  before selecting the child; private working/checkpoint paths are not recents.
  The Home/browser views own only type badges and group/individual sections.
  Project deletion (`PRJ006F339`) also purges the registered collection catalog.
  `BatchCaptionQueueStore` serializes deletion with publication and persists a
  group tombstone / per-child edit generation outside the portable format.
  `BatchCaptionProjectDeletionState.swift` owns the Codable deletion value and
  pending/completed generation transitions; the actor retains preflight, journal
  writes and native removals in their existing order.
  `BatchCaptionQueueDocumentLocations.swift` owns app-root rebasing and
  bookmark-bound manifest recovery. `BatchCaptionQueueSnapshotPolicy.swift`
  owns full queue snapshot admission and explicit-resume cold recovery for both
  local queues and external collections. The narrower deletion-document checks
  remain collection-owned. `BatchCaptionQueueArtifactFiles.swift` owns streaming
  hashes and coordinated proof-checked file replacement; the actor remains the
  serialization boundary for its mutations.
  Its optional pending intent freezes publication after a partial remove while
  preserving saved edit/restore fields; native-tree preflight rejects protected
  or unreadable targets before writing intent. Completion follows native cleanup.
  A cold `restore()` of the current queue finishes a recorded pending intent
  through the same preflighted removal; an unavailable folder keeps it pending.
  A stale collection-folder bookmark resolves to its target and is re-created
  on the next publication; an unresolvable one falls back only to the rebased
  path inside app Documents, otherwise the folder may be chosen again.
  The same local store captures current Documents roots in
  `app-document-roots.json`; only these app-authored roots permit sandbox rebasing.
  External and unknown legacy roots retain their URLs and require valid access.
  Canceled worker snapshots and cold recovery cannot republish deleted projects.
  The coordinator stops the matching run before deletion; ContentViewModel only
  bridges the request and invalidates an open document's delayed save generation.
  `BatchCaptionCollectionStore` validates group identity and contained child
  roots, then deletes native FCPXML/assets/edit receipts while retaining original
  sources and separate SRT/MOV outputs. Individual deletion removes the edited
  child document; its group's immutable analysis checkpoint remains available.
  External access failure leaves the catalog entry available for retry.
  `BatchCaptionCollectionStore.swift` owns the external `collection.json`
  envelope and contained child checkpoint/edit/input paths. It publishes child
  native bundles before the parent manifest, validates input proofs and resolved
  path containment on recovery, and retains previous result generations. Its
  immutable checkpoint path hashes the complete native/output proof set, so
  frame/cache sidecars can advance without changing canonical FCPXML. Recovery
  accepts prior FCPXML/output-based paths only after complete proof validation.
  Unchanged, verified legacy bundles keep their paths instead of duplicating
  large retained MOVs on upgrade. Raw source media remain references.
  `FinalierProjectFormatKit` owns the portable
  collection manifest values and lexical validation, not file-system access.
  `BatchCaptionQueueOriginalMediaResolver.swift` owns proxy/original pairing
  and exact rational frame mapping. `SmartCutOriginalSourceAdapter.swift`
  validates runtime assets before substituting an original for a collection
  proxy; missing or nonrepresentable mappings fail instead of silently exporting
  a proxy or rounding cut boundaries.
  `CollectionCutTimelinePlanner.swift` concatenates validated child cuts with
  exact CMTime offsets and rejects overflow/rounded accumulation.
  `CollectionCutCompositionBuilder.swift` builds mixed-format video instructions
  and exact audio insertions with fit/padding and no time scaling.
  `CollectionCutVideoExporter.swift` routes resolved cuts through SmartCut or
  flattened MOV rendering and consumes durable `_cut_XX` name reservations.
  Reencoded soft-caption tracks are rejected until supported; they are not
  silently discarded. These export boundaries do not own queue selection,
  native-child loading or security scopes.
  `CollectionCutExportCoordinator.swift` owns individual/combined/both selection,
  one cut-export task, operation identity, monotonic active progress capped below
  100%, cancellation invalidation and the destination's per-run output journal
  with MOV/SRT byte proofs. Its injected `ContinuedAnalysisTaskCoordinator` lease
  carries background progress; `ContentView` observes the same shared coordinator
  for scene-phase handling. It takes an immutable queue snapshot of completed
  visible cards, protects current edits, loads children sequentially through the
  processing adapter and holds source scopes through export.
  Store-owned proof-checked cut-input copies isolate subsequent editor saves;
  child cues are clipped to each child's duration before combined offsets, and
  shared `SmartCutSubtitleTrack.normalizedCues` supplies both embedded text and
  SRT. Unknown additional LRF/LRV references fail rather than exporting proxies.
  Queue foreground-open admission locks editing/mutation for that run. Expiration,
  memory pressure, sustained critical thermal state (`THM018` cancel
  escalation) and unauthorized background GPU work invalidate the active
  operation and cancel safely; created results and journal records are retained. The operation outcome determines terminal finish; only
  successful journal persistence followed by a cancellation recheck publishes
  100% progress and the completed message.
  The same coordinator owns private `CollectionCutExportReceipts/<jobID>` records.
  Only explicit Start with the same destination/scope may recover unfinished runs;
  external JSON alone is not an authority. Byte proofs, exact clip/caption times,
  canvas, source bytes and candidate policy identify reusable outputs. Missing SRT
  can finish beside a verified MOV without reencoding; conflicting files are never
  overwritten. Completed recovery consumes ancestor receipts, and one MOV cannot
  fill two output groups. Non-file runtime assets have no reusable fingerprint.
  Hashing runs off the main actor with bounded reads and cancellation propagation;
  its cache lasts only one output group. Physical termination/permission and large
  source hashing cost remain separate gates.
  `CollectionQueueOutputCoordinator.swift` owns explicit individual/combined
  queue output for subtitle-only MOV, burned-caption MOV, SRT and WebVTT. It sorts
  completed cards by natural filename, reads the same proof-checked edited
  child snapshots through `BatchCaptionQueueProcessingAdapter`, keeps source
  access scopes until delivery, and maps exact cut/caption times through
  `CollectionCutTimelinePlanner`. Subtitle rendering and flattened composition
  remain with their existing export owners. It does not mutate automatic queue
  delivery receipts or user projects.
  Compatible sources use SmartCut with soft captions and a cut SRT sidecar.
  Mixed FPS/container formats use explicit reencoding and the same timed SRT;
  the UI identifies that policy. Physical output/termination recovery gates are
  separate from state tests.
  `BatchCaptionQueueCutExportPresentation` carries live value state and the cancel
  action into the iPad timeline's independently placed queue panel. The journal's
  `reencoded` flag identifies flattened reencoding; false means SmartCut and does
  not imply zero partial-GOP reencoding or bit-exact output at arbitrary cuts.
  `BatchCaptionQueueStore.swift`
  owns the durable queue snapshot, recovery validation, staged file writes and
  proof-checked delivery. Process restoration disarms automatic foreground
  resume for every saved phase and converts interrupted running work to paused;
  explicit Resume captures current main settings. Same-process system
  interruption recovery remains owned by the coordinator.
  A per-job, local `panel-dismissed.json` records explicit dismissal synchronously
  and separately from queue snapshots. Late checkpoint/terminal saves cannot
  redisplay a cancelled job; restore keeps its data but stops execution and
  disarms auto resume. This presentation record does not change native projects
  or portable collection manifests. Explicit import/start/group reopen resets it.
  `BatchCaptionQueueProjectProofs.swift` owns native
  proof capture/validation and shared transient-asset/containment policy.
  Required project/manifest proofs are read directly;
  enumerated durable assets retain hashing and containment checks, and capture
  failures carry the failing path and underlying error for diagnostics.
  `BatchCaptionQueueSourceResolver.swift` owns
  recursive folder discovery and duplicate/generated-output filtering;
  `BatchCaptionQueueOutputNamePlanner.swift` is the app naming adapter for
  `TaptionFileSupportKit/TaptionPairedOutputNamePlanner.swift`. The package owns
  sanitization, Unicode/case collision comparison and a shared ordinal for both
  names; the app retains SRT/MOV labels, Codable values and all output I/O.
  `BatchCaptionQueueOutputDestinations.swift` owns the separate SRT/MOV routes
  and collision sets. SRT defaults to the managed Documents/project directory;
  file movies stay beside their source and Photos movies use PhotoKit. An
  explicit Photos SRT directory remains an override. The optional item SRT
  delivery URL keeps legacy queues readable and distinguishes prior delivery
  from writing to the current destination. The coordinator owns missing-project
  folder confirmation and its job/dismissal-scoped pending execution intent;
  Cancel revokes it before returning. ContentView only presents localized copy.
- `UI/Release/Features/BatchCaptionQueue/BatchCaptionQueueCoordinator.swift`
  owns queue controls, one-runner locking, settings freeze, pause/resume and
  recovery orchestration. `BatchCaptionQueueExecutionPolicy.swift` owns selected-run IDs,
  one-retry authority, metadata merge and copied job/item timing for durable
  checkpoints. Live monotonic clock bases remain coordinator-owned and are
  folded once at cleanup; saving does not rebase them. Cancellation revokes
  result admission while retaining the task's separate cleanup identity.
  `CollectionQueueOutputPlan.swift` owns indexed child/clip lookup and stable
  namespaced cue identities for transient exports, preserving authored source
  IDs, FPS, source frames, offsets and editable project data.
  The coordinator owns panel presentation separately from retained
  queue items and delegates durable dismissal to the store. Cancel publishes
  dismissal, records it and revokes execution before returning; cleanup may
  finish asynchronously. iPad/iPhone panel adapters use
  `isPanelVisible`, and a dismissed queue does not own the Auto Caption menu.
  Explicit import, successful group reopen or admitted execution redisplays it.
  `BatchCaptionQueuePanelPresentationPolicy` (`QUEPRJ1129`) narrows that to the
  queue's own work for panel mounts, the status log, saved-menu-settings
  adoption and the Auto Caption/VAD/cut/translation command routing
  (`isPanelPresentedInEditor`): home screen, a queue item or the worker's live
  preview in the editor, a foreground open, a pending queue prompt, or an
  executing queue. With another document in the editor an idle queue is not
  presented and the commands act on that document.
  Pending and completed project/output data survive dismissal.
  A hidden queue releases the foreground editor/menu lock immediately while
  execution, import and foreground-open cleanup still block queue mutation and
  new runs. Initial hydration cannot preview a hidden queue. Explicit Cancel
  cancels its in-flight preview; Pause preserves an independent editor open.
  Foreground ownership and dismissal IDs reject late preview, reanalysis,
  import and collection-open completion.
  Its cached `BatchCaptionQueueProgressEngineAdapter` summary forwards one
  traversal of visible/archived items to the UI-free CoreEngine progress policy.
  Job and active-ID mutations rebuild counts/samples; progress ticks read those
  values without concatenating or filtering item arrays. Unknown/nonfinite
  samples or pending durations cannot publish a nonfinite ETA. No frame timing,
  checkpoint schema or queue execution ownership moves into the library.
  `BatchCaptionQueueActivity.swift` is transient footer presentation, owned by
  this coordinator and fed by the processing adapter. Job/item/run/attempt IDs
  reject delayed activity from a previous retry or source. Duplicate semantic
  values and unchanged 5-percent buckets do not republish. The shared footer's
  `BatchCaptionQueueStatusLogView` observes this current file/stage directly,
  preventing routine editor messages from evicting an active queue status.
  `WhisperRecognitionRuntimeActivity.swift` owns UI-free entered-operation/range
  observations in the Whisper runtime. Streams capture a single subscription;
  token-matched removal cannot clear another attempt. No recognition options,
  timing, transcript, persistence or ContentViewModel feature state moves here.
  `WhisperRecognitionPreparationActivity.swift` owns the request-local concurrent
  audio/model/VAD presentation lanes and completion selection. Its delivery-order
  counter lets the queue reject older callbacks after a main-actor hop.
  `TaptionSpeechRuntimeKit/Audio/WhisperRecognitionAudioPreparation.swift` owns
  bounded sample-based progress, per-stage elapsed metrics and decoded PCM
  measurements. Reuse requires contiguous signed 16-bit mono 16 kHz samples and
  matching written-file format/frame count; other inputs retain file measurement.
  The extraction adapter logs the cache-build costs separately from a cache hit.
  It also owns pending extension selection, duplicate-import confirmation and
  atomic batch admission. The source resolver compares canonical filename stems
  and case-insensitive extensions; a same-extension source remains independent.
  Files, Photos and folder imports choose new inputs before identity duplicates
  are confirmed. Existing cards are retained. Proxy/original links do not choose
  an extension automatically. The panel owns temporary selection controls and
  calls admission only after sheet dismissal; request/job IDs reject late results.
  User-approved duplicates get fresh item state.
  Remove All dismisses/cancels the run and waits for its cleanup before clearing
  every visible/archived queue card. The store retains the preceding job,
  projects and artifacts before the empty queue is published durably. It resets
  progress/ETA and retains folder access; persistence failure restores the prior
  cards only for the legacy direct clear when no new admission is pending.
  Remove All retains its empty/hidden intent, reports publication errors and
  still attempts an independent empty local save. No original, native project
  or delivered output is deleted.
  Collection opening protects current edits. Selected restart captures an
  immutable native edited input and current main settings, creates a new analysis
  generation and runs only that item; other completed items remain unchanged.
  `BatchCaptionQueueProcessingAdapter` forces an edited composition even for one
  surviving clip and requires the composition recognition source before analysis.
  Edited queue cut analysis preserves existing splits. Individual/combined batch
  cut-output orchestration and external-editor round trips remain separate gates.
  Start/resume require an unfinished nonfailed item; failed-only retry requires
  a failed item. With no eligible item, execution exits before settings or
  checkpoint metadata can change. Removing the last pending card disables the
  panel's start/resume action while retaining all completed results.
  Main Auto Caption All Start consumes the same predicate through the queue
  environment. Duplicate confirmation, import, stop cleanup and foreground-open
  transitions block resume; the composition adapter rejects an ineligible start
  before changing keyboard or clip-edit state.
  Start/resume/retry UI requests pass their retry intent through one composition
  callback. `canBeginProcessing` also guards direct coordinator execution before
  any settings/checkpoint mutation, so foreground Auto Caption/export/project
  locks cannot be bypassed by failed-only retry.
  Every start, explicit resume, retry and foreground recovery captures current
  main-menu settings through the composition callback, then freezes that run.
  Item settings fingerprints prevent relabeling legacy or skipped checkpoints.
  Changed settings rebuild only selected unfinished items in a new retained
  artifact generation; successful cards and their outputs remain unchanged.
  The store isolates native snapshots, SRT/MOV and Photos receipts per generation.
  Delivery may replace only bytes matching that item's proven prior delivery;
  unrelated or user-edited same-name files fail safely without replacement.
  Pending cards may be edited before execution or after completion/stop.
  Completed cards may be archived during execution, excluding the active
  runner and foreground-open transition. Post-await results resolve current
  positions by item ID, never by a position captured before card removal.
  Advance only after the active item returns an
  actual terminal result; progress or a persisted intermediate phase is not a
  terminal guard and cannot release the next item.
- The queue's import/source menu uses the existing popup text, button-family,
  spacing and palette adapters. The persistent queue panel matches the Special
  control island's semantic fill, ink and thin pressed-accent cell borders.
  Its local button style draws36pt commands and28pt icons inside44pt touch
  targets; panel content has19pt insets on all sides when expanded, the boxed
  list has8pt insets, and48pt rows include symmetric vertical padding. Only
  the panel carries an outer border; rows use a thin bottom divider.
  `TaptionSpecialControlChrome.swift` owns the shared cell fill/border/pressed
  visual modifier used by the queue and Special controls; it owns no gestures,
  keyboard preservation or execution state.
  iPad has one visible panel
  opposite the Special controls. `ContentView` owns one iPhone panel across
  Home and the editor, using the same geometry policy and transport preferences;
  the phone does not also mount a panel inside the touch widget. Its bounded
  bottom region reserves the footer's minimum touch height, and its input shape
  follows the measured panel frame. This presentation state never owns queue
  work, settings, recovery or output delivery.
  `FooterVideoTransportControlsView` publishes its visible global chrome frame;
  `EditorCanvasView` routes those measurements through the environment.
  The app's `BatchCaptionQueuePanelLayout.swift` forwards to
  `TaptionCoreEngine/Presentation/BatchCaptionQueuePanelLayout.swift`, a
  Foundation geometry policy separate from the SwiftUI panel. It rejects invalid coordinates, filters distant/duplicate
  transport frames and prunes contained free rectangles. It excludes transport/control
  column bounds, uses remaining width or a free vertical region, and sizes the
  collapsed header to the measured transport height. Short/narrow expanded
  panels scroll their own content; geometry never mutates queue execution.
  The toolbar remains one row (scrollable on compact widths), cards use an
  independent boxed vertical list, and aggregate progress includes archived
  completed cards. Expanded viewports reserve the height of three compact
  cards from the shared minimum touch height, row spacing and local inset.
  In portrait, the layout chooses the widest free region after subtracting
  measured transport controls and the special-button column. Its expanded
  height is capped at320pt and its collapsed height matches measured transport
  height. Portrait headers and card name/status/media/duration use one line;
  ordinary side layouts keep their paired rows. Narrow portrait windows retain
  horizontal access to the full row rather than dropping actions. Long failure text has a
  full-message popover and cannot stretch one card without bound.
  Duration/FPS display uses the package's finite-safe
  `PackagedBatchCaptionQueueMediaFormatting`; it does not quantize document/media time.
  Header text stays on bounded lines, and short viewports scroll their outer content
  while retaining the three-card list viewport. This sizing does not enlarge
  the panel's free region or overlap transport controls. Cancel preserves
  pending work and all completed results.
  Adding inputs after every completed card in a finished queue has been
  removed saves the prior job and admits a new queue with fresh settings and
  progress. Valid folder permissions are reused; prior job directories and
  foreground editable projects remain intact.
  The import menu keeps the shared bottom-leading card placement. A bounded
  vertical scroll viewport preserves reachable controls on short screens;
  short content aligns at the bottom, while overflowing content scrolls.
  The scrim uses the existing tap-dismiss overlay independently of card actions.
- `BatchCaptionQueueWorkerConfiguration` owns frozen settings application and
  verified model metadata/URL transfer. Its cancellable publication wait never
  cancels the editor's shared hydration task. `BatchCaptionQueueProcessingAdapter`
  calls this configuration owner after media preparation and before analysis. Frozen queue model
  selections and active recognition tasks remain independent; the worker does
  not require an editor appearance to know the installed models. The adapter
  preserves the ready-source preview gates through
  `EditorInterfaceSettings.applyingAutoCaptionFeatureGates`; the two physical
  i7 selectors in `BatchCaptionQueueUITests` use the actual folder picker,
  verify the selected gates and benchmark the real admitted queue, and
  `testQueueMultiSelectStartsWithSRTFolderAndCancelsBeforeProcessing` checks
  the three selected buttons, SRT-only state and cancelled preflight.
  A ready-source queue preview captures the foreground Auto Caption gates
  before media attachment and restores only those gates through the existing
  interface merge policy before releasing foreground-open ownership. Saved
  completed-project previews retain their project gates. The configuration
  owner emits snapshot/actual-stage, model, filter and silence-setting evidence
  without logging user note or subtitle text (`IPQ013H454`).
  It composes a dedicated headless `ContentViewModel` for sequential
  processing, separate from the visible
  editor. Worker settings stores, recent entries and backups are isolated;
  it cannot publish the global editor theme, scrub preference or speaker
  engine selection. Its frozen speaker engine and saved scrub preference are
  model-local. The worker
  unloads its media after each item's terminal return. Queue state,
  persistence and lifecycle stay with the Store and Coordinator.
- `ContentView` owns separate queue translation coordinators/session hosting.
  Queue pause/cancel targets only the worker; foreground project opens are
  independently serialized and may continue while the queue runs. The
  Coordinator's queue-mutation lock remains active; its foreground-document
  lock releases after a completed item has actually opened. Foreground open
  generations serialize transitions and retain the interaction lock until the
  expected editable project and its media are ready; stale opens cannot unlock
  a newer transition or publish errors into a different queue.
- `BatchCaptionQueueStore.editableProjectURL` validates the completed native
  checkpoint, publishes a proof-checked project/assets copy under the job's
  editing directory and reuses that copy on subsequent opens. Editor saves
  never target the immutable queue checkpoint or its delivered SRT/MOV. Queue
  processing publishes the current worker into a transient foreground preview
  after protecting user edits. The existing
  continued-analysis lease, GPU eligibility, expiration and `THM018` thermal
  ladder still govern execution when the app leaves the foreground.
- Folder imports recursively include videos. Processing stores numbered,
  collision-safe SRT captions in the managed project folder or an explicit
  subtitle-folder override. Videos are encoded/delivered only from explicit
  output actions. Confirmed no-speech items keep an empty SRT; a recognition
  failure is never no-speech success. The subtitle footer popup chooses SRT or
  WebVTT before the folder picker.
- A single active-run lock prevents overlapping queue runners. Recovery
  restores the persisted job, validates source/output proofs and resumes only
  unfinished work without overwriting confirmed assets. If Photos delivery
  cannot establish whether an asset was saved, require checking the existing
  Photos asset before retrying; do not report success or save a duplicate by
  assumption.
- Source, documentation and automated evidence do not establish physical
  behavior. iPad/iPhone install, readback and runtime observation remain
  explicitly unverified until separately completed.

### Queue output progress and subtitle-only preparation (`QEP014R459`)

- `CollectionQueueOutputCoordinator` owns each output operation, monotonic work
  progress, terminal error/cancellation and stale callback rejection.
  `CollectionQueueOutputActivity` is transient presentation only; no queue or
  project schema changes. `CollectionQueueOutputStatusView` observes that owner
  and shows filename, stage, frame coverage and measured stage elapsed time.
- `BatchCaptionQueueProcessingAdapter.subtitleExportSnapshot` admits only
  validated frame sidecars without transitions/filler or translation/avatar
  restoration. It reads edit data and source metadata without preparing an
  editor player, seek preview or waveform; unsupported snapshots keep canonical
  preparation. Original access, source fingerprint checks and immutable export
  snapshots retain their existing owners.
- `SubtitleVideoExportEvaluationSchedule` skips frame evaluation only across
  static cue/gap intervals. The renderer preserves every configured avatar frame,
  original alpha encoder settings, sample timestamps and explicit end time.
  Typed renderer activity reports hardware preparation, raster, encode, thermal
  wait and finalization; runtime timing remains distinct from a simulator CPU
  evaluation benchmark.

### Queue start and selected per-file outputs (`QFL014T461`)

- `BatchCaptionQueueRunCoordinator`, retained by the queue coordinator, owns
  transient video multi-selection, destination admission, security-scope lifetime
  and the serial SRT / subtitle video / burned cut video / cut video chain.
  There is no new queue or project persistence schema.
- Every run includes SRT to a selected folder. Each selected video independently
  selects Photos or a folder before recognition starts. All outputs use the
  visible queue's successful original files separately; completed captions are
  reused. Selection and card removal stay frozen for the active output intent.
- `BatchCaptionQueueCoordinator` remains the sole recognition/retry/persistence
  owner. It hands off only after terminal persistence and cleanup. Pause retains
  destinations; cancellation, failed preflight or a stale run callback cannot
  advance to another export. Destination scopes are released at termination.
- Existing output coordinators own rendering, progress, file/Photos validation
  and errors. Their completion callbacks run after releasing their queue locks;
  any failed or cancelled output terminates the pending output chain.
