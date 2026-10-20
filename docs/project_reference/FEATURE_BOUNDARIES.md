# Taption feature ownership contract

This contract applies to every net-new feature after the current stabilization
baseline. It prevents feature state, async lifecycle, persistence and UI
coordination from accumulating in the app-wide `ContentViewModel` extension
set.

## Help guide navigation

- `Core/Common/Help/HelpContent.swift` owns stable four-section and per-slide
  navigation identities. Labels and descriptions come from `Language/screens/help.json`.
- `UI/Release/Components/Help/HelpScreenView.swift` owns section/item selection
  and renders one selected guide slide. Existing legal and reference topics
  remain accessible; guide selection does not mutate editor or project state.
- Existing Help translation/cache owners retain language persistence. Recorded
  UI media must match the selected action, language and theme; navigation alone
  is not proof of recorded or physical action playback.
- Focused navigation/copy proof belongs to `HelpScreenViewTests.swift`.
- Missing Help metadata falls back to independently generated localized
  strings under the same stable slide IDs, without a second authored copy.
- `HelpContent.swift` also owns recorded-example frame selection (12 fps,
  forward/reverse and direct-input hold). `HelpScreenView.swift` owns the
  selected example's cancellable image loading and playback lifecycle, with
  no player, project or persistence mutation. Local `Resources/Help*.bundle`
  assets retain capture provenance; only matching action/language/theme
  variants are selected. Missing variants retain the existing illustration.
- `UI/Release/Components/Help/HelpGestureOverlayView.swift` owns the drawn
  trackpad-gesture overlay on recorded tutorial clips (step → gesture mapping,
  touch-widget region, reduce-motion resting pose). It is presentation only.
- `Core/Common/Help/HelpTutorialSampleMedia.swift` only locates the bundled
  Help example (`Resources/HelpSample/`: `finalier_sample_intro.mp4`, 960x540,
  30 fps, 1692 frames, narrated by two provider library voices;
  `finalier_sample_intro_reference.srt`, ten canonical cues;
  `finalier_sample_intro.provenance.json`). Opening the video goes through the
  existing file-import path (`ContentViewModel.handleImportedFiles`); Help
  itself never mutates the project. The reference subtitles are deliberately
  not a companion name, so the video opens without subtitles.
- Help guide chapter start states (`HLP015G503`): `Core/Common/Help/HelpStartStateCatalog.swift`
  owns the twelve recipes (data only). DEBUG-only `UX/Release/HelpStartStateBuilder.swift`
  writes them as `.finalier` packages through `FinalierProjectStore.publish`
  (the example video is staged beside the packages; ids and save time are fixed).
  `UX/Release/HelpStartStateSeam.swift` (DEBUG, internal channel through
  `HelpScreenshotForceState`) opens a start state from `AISS_HELP_START_STATE`,
  `AISS_HELP_START_STATE_DIR`, `AISS_HELP_START_STATE_BUILD` and reports the
  app's own state (`status.beta_device_test` accessibility value prefixed
  `help_capture_state:`, optional file `AISS_HELP_CAPTURE_STATE_PATH`). Start-state
  analysis is the render pipeline's ground truth, not analyzer output.
- Ship gate: `Core/Common/Help/HelpGuideShipGate.swift` (pure rules) and
  `Components/Help/HelpGuideShipGateLive.swift` (asset catalog, shortcut and gesture
  catalogs, localization). The public channel (`AppChannel.release`) presents the
  guide only when no step violates a rule; internal builds keep placeholders for
  review. `ios/Scripts/check_help_guide_ship_gate.py` applies the same rules to the
  repository for release closeout.

## Software keyboard subtitle toolbar

- `UI/Release/EditorCanvasView+SoftwareKeyboardToolbar.swift` owns the five
  keyboard editing controls, their visibility and placement above the actual
  playback transport frame. On a portrait phone it uses the preview's interior
  so the subtitle editor and preview controls remain accessible. It adds no
  document or persisted state.
- `EditorTextInputNavigationController` routes a tap only to the currently
  focused subtitle ID. `SubtitleMultilineUITextView` retains native deletion,
  space insertion, composed-character cursor movement and bounded soft breaks.
  The existing keyboard-preserving button owns touch/focus retention.
- `VideoPlayerPanelView.swift` owns the weak, view-lifetime control exclusion
  registry. The toolbar opts out of the window-level video pan/tap owner only
  within its live bounds; no persisted interaction region is introduced.
- `SubtitleSoftwareKeyboardToolbarTests.swift` covers visibility, geometry,
  action order, localization and focused text mutations. Simulator touch proof
  separately checks keyboard retention and absence of subtitle splitting.

## Files-visible storage and external SRT preview

- `Core/Common/Utilities/TaptionFileStorageLayout.swift` owns launch-time migration
  of the known model roots from public Documents to private Application Support.
  Same-volume moves retain bytes; conflicts are archived without replacement,
  failures leave unmoved input for retry. Unknown user documents and recovery
  projects outside `project` are not classified by their names or relocated.
- The same owner moves `Documents/Avatars` to `Application Support/Avatars` and
  `Documents/huggingface` to `Application Support/huggingface` (owner request
  2026-10-19: app-internal data is not a user document). It alone may name the
  old Documents locations; `avatarsRootURL`/`huggingFaceRootURL` are the only
  path sources. Avatar collisions archive under
  `TaptionAvatarReferences/Legacy/Conflicts`, Hub collisions under
  `huggingface/.legacy-conflicts`. The Hub cache is excluded from backup; avatar
  sheets are user-authored and stay in backup.
- `SpeakerAvatarImageSheetStore` keeps user-authored Talking/Expression sheets and
  Templates under private `Application Support/Avatars` (not visible in Files);
  the in-app importer is the user route. Bundled references, previous BuiltIn
  copies and the migration receipt reside in private Application Support.
  Imported-pack/project identities and their existing private pack store remain
  unchanged. Deleting the user workspace cannot delete bundled avatars.
- Whisper menu and recognition lifecycle adapters, and the diarization model
  installer share private model roots. Existing model validation and deletion
  owners retain their responsibilities; Documents is a legacy read/migration path.
  `SpeechRuntimeDecoder` always hands WhisperKit the private Hub tokenizer folder
  (`Application Support/huggingface`); WhisperKit's own `Documents/huggingface`
  default is never reached. `TaptionGeneratedDocumentStore` reserves `Avatars`
  and `huggingface` names so cleanup never classifies a pending-migration root.
  Focused proof: `TaptionFileStorageLayoutTests`,
  `TaptionPrivateStorageSourceContractTests`.
- `Core/Common/SRT/SRTDocumentPreview.swift` owns a bounded, coordinated, scoped
  read-only SRT snapshot. `UI/Release/Features/SRTDocumentPreview/` owns loading,
  cancellation, stale-completion rejection and themed presentation. ContentView
  only routes external file URLs and blocks editor input while the preview is
  presented. External preview clears a pending UI-copy translation prompt; its
  presence prevents a new automatic prompt from covering the document. Preview
  never invokes editor import, undo or save.
- The SRT-only decoder in `SRTDocumentPreview.swift` owns BOM/UTF-8 and strict
  CP949/EUC-KR/Windows-1252 selection for both preview and import. The import
  bridge validates the complete cue and sidecar snapshot before changing the
  selected file, project subtitles, style, autosave or Undo state. General text
  import keeps its existing decoding route.
- Info.plist imports the existing SubRip interchange type and registers Taption
  as a Viewer with Default handler rank. iPadOS chooses the active handler; an
  app cannot overwrite another app's or the user's association preference.
- Storage migration and SRT tests prove bytes/encoding/input limits; Files and
  real external-provider association are separate physical behavior gates.

## App-wide external keyboard remapping

- `UX/Release/KeyboardShortcutCatalog.swift` owns stable action IDs, default
  chords, conflict validation and the effective Help/HUD route projection.
  `Core/Common/Utilities/EditorInterfaceUserSettingsStore.swift` owns the
  versioned app-wide `keyboard_shortcuts.json` overrides. Project-specific
  special-button bindings remain in the existing project settings.
- The global and subtitle-text responders dispatch effective commands to the
  existing editor actions. `KeyboardShortcutsHelpView.swift` owns capture and
  reset controls; `ContentViewModel` publishes a settings mirror for view
  composition and does not persist shortcuts into a project file. Fixed text,
  Undo/Redo and iPadOS keys remain outside the override catalog.
- Catalog, persistence and responder tests cover simulator behavior. Actual
  external keyboard/IME and focus capture remain a physical-device gate.

## Burned-video loudness normalization

- `Core/Release/Export/StreamingLoudnessNormalizer.swift` owns streaming
  integrated loudness, true-peak measurement and uniform PCM gain. The
  burned-video renderer measures the final edited audio, applies gain to the
  continuous export audio and reads the encoded result back. WebM Opus has a
  format-specific decoded readback in `AV1WebMExportCoordinator.swift`.
- `BackgroundBurnedExportJobStore.swift` owns the opt-in settings, input
  identity, measurement and single correction attempt in the durable job.
  The runtime orchestrates measurement, render, readback and fail-closed peak
  validation. `ContentViewModel+BackgroundBurnedExport.swift` only snapshots
  the app setting; Smart Cut's source-copy path is outside this feature.
- Streaming analyzer, job-store and settings tests own focused proof. A
  hardware export and listening/thermal check remain separate physical gates.

## WebVTT subtitle export

- `Core/Common/WebVTT/WebVTTFormatter.swift` owns the WebVTT header, cue
  timestamps, text escaping and per-line voice annotations. It consumes the
  existing FPS-corrected subtitle snapshot and preserves cue order, overlap
  and silent-gap filtering without changing the SRT serializer.
- `UI/Release/WebVTTExportDocument.swift` owns UTF-8 file delivery;
  `ContentViewModel+Export.swift` and the footer route only connect the
  existing subtitle snapshot to that document. Exporting VTT does not modify
  SRT style defaults or the native project schema.
- Formatter, model export and footer contract tests own direct proof. Safari
  subtitle-track playback is a separate simulator display gate.

## Transcript, QC report and WebVTT import

- `Core/Common/Transcript/TranscriptFormatter.swift` owns display-only TXT /
  Markdown transcript text (gap and blank cues skipped, per-line speaker runs,
  optional timecodes, same-speaker merging). `QCReportFormatter.swift` owns the
  read-only QC CSV / text rows built from the existing per-cue lint findings
  with the SRT export's cue numbers, end normalisation and timestamp codec.
  Both consume the FPS-corrected snapshot and never write project state.
- `UI/Release/TextReportExportDocument.swift` owns UTF-8 delivery and the
  pending payload type; `ContentViewModel+TextReportExport.swift` owns the
  request/completion state (`isTextReportExportPresented`,
  `textReportExportPayload`, one `fileExporter` in `ContentView`). The payload
  is formatted once per request and cleared on completion. The footer export
  menu only routes four destinations to it; SRT/WebVTT/video routes and the SRT
  save format are untouched.
- `Core/Common/WebVTT/WebVTTParser.swift` owns bounded WebVTT reading: header,
  cue ids and settings ignored, `NOTE`/`STYLE`/`REGION` ignored, `<v Name>`
  mapped to speaker slots, entity decoding, optional hours. A malformed cue
  rejects the whole file. `ContentViewModel+WebVTTImport.swift` validates the
  parse first, then installs it through `replaceImportedSubtitles` like an SRT
  (same 16 MB limit and decoder, frame quantisation, Undo reset, autosave
  flush) and clears the SRT save target so a `.vtt` is never rewritten as SRT.
  `SRTDocumentPreview.isWebVTT` only widens the shared bounded reader; the SRT
  preview route stays SRT-only.
- Proof: `WebVTTParserTests`, `TranscriptFormatterTests`,
  `QCReportFormatterTests`, the import/save-export model tests and the footer
  contract test. Files-provider and physical share-sheet proof are separate gates.

## Shared file and queue policy libraries

- `TaptionFileSupportKit` owns filesystem change stamps, bounded streaming
  SHA-256 proofs, proof memoization that checks fresh source identity, strict
  contained relative paths (portable names or literal legacy asset names),
  bounded metadata reads and deterministic checkpoint
  digest values. File-change metadata is not a full content-equality proof.
- The app owns security-scoped access, coordination, atomic publication,
  deletion, queue/project settings and UI. File proofs keep their existing
  `byteCount`/`sha256` persisted keys. Checkpoint digest ordering and domain
  separators stay compatible with current collection revisions.
- `TaptionCoreEngine` owns UI-free queue phase values, cold-recovery phase
  mapping, retry-budget admission, elapsed-time arithmetic and monotonic active
  output progress. App adapters own localized titles, current job identity,
  checkpoint publication, cancellation, leases and terminal success admission.
- Fresh stat tokens are shared by waveform and prepared-output reuse. Failed
  identity lookup cannot admit prepared output or a memoized file proof.
  Full streaming proofs reject source changes during their read.
- Package tests prove policy and file contracts; the app's focused tests prove
  adapter behavior. External providers, physical UI, real codecs, listening and
  thermal behavior remain independent gates.

## Temporary/cache storage routing boundary

- `Core/Common/Project/ProjectBrowserSelectionPolicy.swift` normalizes transient
  browser selection; `SharedEditorHomeViews.swift` owns the selection UI. The
  existing deletion bridge serializes native/group owners, preserves failed
  entries, and purges only successfully deleted catalog entries.
- `Core/Common/Diagnostics/TaptionGeneratedDocumentStore.swift` owns explicit
  receipts for disposable analysis copies/derivatives under Documents. It
  excludes native documents, exports, models and queue truth; identity,
  symlink containment and retained project/queue/current-media references gate
  unlink. Unknown ownership or unreadable references defer reclamation. The
  settings bridge admits cleanup only while analysis/save/export is idle.
  Focused tests: `ProjectBrowserSelectionPolicyTests`,
  `TaptionGeneratedDocumentStoreTests`, and the project-browser import tests.

- State and policy live in `Core/Common/Diagnostics/TaptionTemporaryWorkspace.swift`:
  owner/path inventory reports logical and allocated bytes, active files are
  excluded, legacy roots are reset once per schema generation, and the shared
  quiescent aggregate target is 2 GiB. The idle/background entry point refuses
  main-actor or active-work calls.
- `TaptionManagedCacheTransactionCoordinator` is the coordinator for active
  staging and generation publication. It owns no project or export state.
- `Core/Common/Diagnostics/TaptionGzip.swift` owns bounded streaming,
  cancellation, CRC/ISIZE verification and atomic gzip publication. Native
  MP4/MOV/model containers and existing `.gz` logs are classified as already
  compressed and are not nested.
- `SubtitleAutosaveBackupStore.swift` owns compressed recovery generations and
  publishes a complete pointer only after all three payloads verify. It does
  not read pre-generation legacy files; the reset lane may discard those files
  and recovery is recreated on the next autosave.
- `WaveformDiskCacheStorage.swift`, `AV1EncodedMediaCache.swift`,
  `VideoPreviewProxyCache.swift` and `NLESeekOptimizedPreview.swift` own their
  cache payloads and LRU metadata while routing aggregate eviction and active
  generation safety through the shared coordinator. CoreML/E5RT and native
  Whisper/model caches remain native-owned and rebuildable.
- Canonical `.taptionproj` packages, source media and user exports are outside
  every reset/eviction root. Focused proof starts with storage-scope,
  generation-race, gzip integrity/cancellation/concurrency, inventory and
  aggregate-LRU tests, followed by existing owner cache/autosave suites.

## Define the boundary before source edits

Before implementation, add the feature's exact primary owner and focused tests
to `CODEMAP.md`. Select one owner for each required layer:

| Responsibility | Default source shape |
|---|---|
| UI state, intents, presentation model and coordinator | `ios/Taption/UI/Release/Features/<Feature>/` |
| UI-free policy, timing, algorithms and resource decisions | the closest `Core/Engine/`, `Core/Release/` or `ios/Packages/` domain |
| Project schema, codec and migration | the closest `Core/Common/Project/` owner |
| App composition bridge | a narrow `ContentViewModel+<Feature>.swift` adapter |
| Focused proof | matching unit tests plus the required simulator or physical lane |

Use only the layers the feature actually needs. A feature folder is an ownership
boundary, not permission to create duplicate policy or storage.

## Component registry and dependency graph boundary (`PL8R4M2Q7V`, Phase 0)

- `ios/Scripts/build_dependency_graph_report.py` is the read-only Phase 0
  owner. Its component graph reconciles Xcode-linked products and targets,
  all local `Package.swift` manifests, `Package.resolved` pins, declared
  binary targets and native/runtime provenance. The dated evidence also keeps
  the app-owned direct-import and bridging-header observations separate, since
  Xcode product linkage alone does not identify adapter ownership.
- The registry direction is always `consumer -> dependency`. Every node has a
  stable ID, kind, scope (`shipping` or `build_test`) and source owner; every
  edge has a relation, scope and a resolvable provenance owner. The
  `swiftpm_manifest_dependency`,
  `xcode_package_product`, `declared_binary_target`, `xcode_framework` and
  `native_source_provenance` are the only Phase 0 relations. A direct Swift or
  C bridge import is an adapter observation and never licenses a reverse
  package edge.
- `ios/Reports/PL8R4M2Q7V/dependency-graph.json` and
  `ios/Reports/PL8R4M2Q7V/dependency-graph.md` are the date-fixed snapshot for
  this request. They are evidence of the inspected worktree, not source of
  runtime version truth, package resolution, build output or license approval.
  The report must never resolve packages, build targets, move source or change
  the Xcode project.
- The focused route remains
  `ios/Scripts/test_build_dependency_graph_report.py`: deterministic output,
  bidirectional manifest/Xcode reconciliation, shipping versus build/test
  scope, binary/native runtime coverage, adapter inventory and directed-cycle
  readback. A clean inventory and zero detected cycles do not admit a module
  extraction or a runtime change.
- Phase 0 closes only the read-only graph and component-registry contract.
  Detailed Version now consumes the generated
  `Resources/DependencyVersions.json`; the deleted
  `TaptionDependencyCatalogKit` is not a runtime owner. Package target
  restructuring, new packages, VAD runtime extraction and catalog schema
  changes each require a separate allowlist, owner registration, focused proof
  and build/runtime evidence.

### Phase 0 module boundary candidates

No new module is admitted by Phase 0. If Phase 1 proposes one, the following
forbidden edges apply before implementation:

- `DependencyVersions.json`: is generated from pinned repository inputs and may
  be decoded by Help presentation; it must not own graph discovery, package
  resolution, network access or runtime execution.
- `VADRuntimeExtraction`: may expose a narrow audio-buffer/result contract and
  an explicitly admitted native facade; it must not import SwiftUI, UIKit,
  AppKit, project/store models, `ContentViewModel`, WhisperKit, FluidAudio,
  Translation or export/render packages.
- `NewUIFreePolicyPackage`: may depend only on its lower-level value/policy
  packages and permitted system value frameworks; it must not import the app,
  UI frameworks, project persistence, media/player objects, external
  transports or a higher-level package. In particular, no reverse edge may be
  added from `TaptionSubtitlePolicy` to `TaptionVideoOutputKit`, from
  `TaptionCoreEngine` to `TaptionSpeechServerCore`, or from any package to an
  app-owned adapter.

## Project format package boundary (`PL8R4M2Q7V`, Phase 3.1)

- `ios/Packages/TaptionProjectFormatKit/` owns only Foundation/CryptoKit-based persisted
  project/interchange DTOs, stable coding keys, schema identity and deterministic
  validation. It owns the FCPXML-assets manifest, project-browser metadata,
  marker and edit-environment sidecars, their deterministic migrations,
  FCPXML/SRT time codecs, shared chapter text formatting and byte/hash integrity
  without changing persisted coding keys.
- The canonical writer, reader and managed-project store consume package DTOs
  directly. App adapters remain only when they convert app models or add frame
  semantics; file coordination, path containment, atomic publication, rollback
  and security-scoped access remain app-owned.
- Chapter marker filtering, frame conversion and the export's first-chapter
  zero origin remain app-owned; export and navigation use the package text codec.
- The package must not import SwiftUI, UIKit, AppKit or AVFoundation. CryptoKit
  is admitted only for deterministic project-asset SHA-256 validation. It owns no
  app models, project stores or security-scoped URL owners. It does not create a
  second project model or change `.fcpxml`, `.assets` or future `.taptionproj`
  authority.
- Focused proof is `TaptionProjectFormatKitTests` plus the existing
  `FinalierProjectStoreTests` and `LocalAISSProjectStoreRenameDuplicateTests`.
  Xcode linkage, dependency-catalog reconciliation and an app compile prove the
  adapter boundary separately from package round-trip behavior.

## Standalone VAD runtime boundary (`PL8R4M2Q7V`, Phase 4)

- `ios/Packages/TaptionVADRuntime/` owns the pinned libfvad C payload, its
  source/license provenance, the narrow C bridge and a Swift detector facade
  that manages one native handle and returns only speech/non-speech frame
  decisions. The package keeps `libfvad` and its wrapper identity separately
  versioned in Detailed Version.
- `Core/Release/Speech/VoiceInputWebRTCVAD.swift` remains the app adapter. It
  owns AVAudioConverter use, supported-rate selection, 20 ms framing, padding,
  hangover, minimum duration and final segment assembly. Media extraction,
  waveform/VAD settings, project persistence, STT publication and UI remain in
  their existing app owners.
- The package must not import AVFoundation, SwiftUI, UIKit, app models,
  ContentViewModel, project storage or WebRTC APM. It must compile only the
  pinned standalone libfvad payload and preserve its existing BSD-3-Clause,
  PATENTS and AUTHORS files plus bundled app notices.
- Focused proof is the package C/Swift detector suite, existing live/input and
  media VAD suites, source-pin/hash and release-notice audits, dependency graph
  reconciliation and a shipping-app compile. Frame decisions and segment
  boundaries must remain exact across the package seam.

## VAD display boundary (`VAD013D433`)

- `EditorInterfaceSettings.showsVADRegions` owns the per-project display choice.
  `WaveformPanelView` and the GPU draw configuration use it only to gate
  speech-band drawing; switching visibility reuses the prepared VAD buffer.
  Subtitle, marker and clip snapping still consume the original VAD ranges.
- `VADDisplayAnalysisPolicy` and the existing model VAD loader run detection
  once when display is requested and the current project has no completed VAD
  result. Current sensitivity and noise settings are reused without changing
  the Auto Caption VAD gate. Project VAD provenance and storage stay with their
  existing owners.
- Focused proof covers settings round-trip, result reuse, an empty completed
  result, duplicate-request prevention, waveform visibility and project reopen.

## Factory and project-settings boundary

- `Resources/FactoryDefaults.json` is the single immutable factory-value
  source. Its decoder fails closed when the bundled contract is absent or
  malformed; Swift fallback literals must not duplicate the shipping values.
- Existing preference stores own the most-recent and explicit My Defaults
  layers. A saved value wins over the factory contract, and opening a managed
  project publishes that project's complete versioned settings snapshot.
- `TaptionProjectUserSettingsAsset` owns project encoding and migration.
  `ContentViewModel` only captures or applies the immutable snapshot and marks
  it dirty for the existing save owner.
- Auto Caption Save uses the existing user-settings file and preference stores.
  `AutoCaptionSettingsStore` also owns reusable translation choices, excluding
  generated tracks, inferred source-language data and active track identity.
  Successful menu Save persists the global recognition model order and full
  STT2-comparison choice; `ContentViewModel.init` hydrates and normalizes that
  selection for the editor runtime. Queue workers skip this global hydration
  and receive their frozen run settings from the queue owner.
  `WaveformVADRunPopupView` owns the transient menu-open/last-successful-save
  comparison; `AutoCaptionMenuSettingsSnapshot` builds named before/after changes.
  Failed saves retain that comparison baseline and never emit a success report.
  `ContentViewModel+LoadedMediaSession` restores saved Auto Caption gates when
  opening new media; managed project snapshots and ready-queue previews keep
  their own settings precedence.
  `AITranslationProviderCoordinator` persists only the selected service/model
  after successful menu Save; external request/response/proposal data stays transient.

## Project-browser edit boundary

- `SharedEditorBottomMenuViews` presents one Open Project entry. Its browser
  shows saved group/individual projects and a localized Open File or Folder
  command for Taption, Final Cut FCPXML and LumaFusion. `ContentView` forwards
  that command to the existing guarded project-folder/transfer-file picker;
  no new import state or project format is introduced. Legacy phone action
  identities remain stable while its redundant import row is hidden.
- `LocalAISSProjectStore` owns title validation, managed-project rename,
  bounded memo normalization, atomic metadata writes and rollback. It also
  resolves pending project-deletion intents; malformed or unattributed
  nonempty quarantine state is retained and cannot prune the matching recent
  entry until deletion is established. `LocalAISSProjectStoreTests` covers
  corrupt-intent recovery and recent-entry preservation. Import name collisions
  rebind a validated native frame snapshot through the same identity-change
  transaction as rename/duplicate, preserving Photos-backed clip maps even when
  the canonical FCPXML contains captions only.
- Browser views own only the trailing swipe action and edit draft. The memo is
  presentation metadata stored inside the existing generated assets folder;
  it does not alter subtitle, timeline or source-media truth.

## Popup menu presentation boundary (`MNU014S460`)

- `UI/Common/TaptionPopupMenu.swift` owns transient menu visibility, source
  anchoring, bounded card placement, scrolling, dismissal and shared command
  chrome. It consumes existing ThemeKit metrics and the live app palette.
- Context-menu triggers own only the long-press/card presentation. Callers keep
  short-tap actions and the media-session, selection and text-editing gates.
- Menu callers retain their existing selection, confirmation, export and
  document callbacks. A command executes once before clearing presentation data
  in the same input callback; close/outside taps only update that binding.
- A successor menu waits for the previous app-owned UIKit controller's dismissal
  completion. Pending presentation is cancelled when its anchor is removed;
  unrelated system controllers are never dismissed by this handoff.
- System document/Photos pickers and permission alerts retain their native
  owners. No menu state, persistence or editing logic moves to ContentViewModel.

## Project and queue trace boundary (`PRJ014Y466`)

- `ProjectOperationTrace` is a transient Sendable log value carrying one operation
  ID, monotonic elapsed time and contextual group/queue/child IDs. It uses the
  existing `AutomationLogger` masking and asynchronous writer. It owns no task,
  persistence, document mutation or user-visible status.
- The project browser keeps the trace with its confirmation targets; the model,
  queue coordinator and store forward it through admission, path resolution,
  durable deletion intent, native-file removal and catalog update.
- The queue coordinator keeps an import trace across extension/duplicate choices
  and a creation trace across the managed-folder confirmation. Store publication
  adds filesystem stages and bounded underlying errors, retaining the existing
  source/output preservation, atomic publication and late-work rejection rules.
- Ordinary successful progress saves stay quiet. Explicit creation/import actions,
  first queue/group publication and failed writes emit records. No trace field is
  added to portable projects or queue snapshots.

## ContentViewModel boundary

`ContentViewModel` may:

- construct the feature owner from existing app dependencies;
- route user intent into the feature coordinator;
- project immutable feature presentation state into existing views;
- apply an explicit feature result to the owning project/document API.

`ContentViewModel` must not become the feature's:

- state machine or navigation lifecycle;
- model-download, analysis-job or cancellation owner;
- cache, retry, debounce or resource-pressure policy;
- persistence schema, codec or migration implementation;
- algorithm or duplicate source of timing/frame truth.

Feature-owned async work must have cancellation, stale-result rejection,
memory/thermal handling and a single publication owner before it is connected
to the app model.

## Clean-room edit command boundary (`PIRE827B02`, P0–P4)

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

## AV1 workflow boundary (`AV1R4M2Q7V`)

- `Core/Codecs/MediaIngestCodecPolicy.swift` owns content-derived import
  admission. `Core/Codecs/MediaCodecAV1OutputPolicy.swift` owns output preset,
  profile, rate-control and backend selection. Both are UI-free and fail closed;
  neither may create files, choose a silent HEVC substitute or claim a backend
  from a codec constant alone.
- Existing `Core/Release/Media/AV1*.swift` services own bounded compatibility
  derivatives. `AV1EncodedMediaCache.swift` owns exact source/policy identity,
  atomic publication and reuse. The original media remains canonical and is
  never replaced by a derivative.
- `Packages/TaptionDav1d/` owns the pinned permissive AV1 decoder.
  `Packages/TaptionWebMCodecs/` remains the only Matroska/WebM parser and owns a
  future narrow AV1/Opus packet and mux seam. Any libaom encoder must live in a
  separately pinned package after code, model-free artifact, patent, notice and
  reproducibility admission; it may not turn into a generic codec framework.
- Future `UI/Release/Features/AV1Workflow/` state/coordinator owns one immutable
  request, progress, cancellation, typed failure and explicit alternative
  approval. `ContentViewModel+AV1Transcoding.swift` may bridge that owner to the
  current project and export snapshot, but may not own packet queues, encoder
  sessions, cache lifecycle or project persistence.
- WebM with AV1 video and Opus audio is the first AV1 output container. AV1
  output is opaque. Alpha remains an explicit HEVC-with-alpha route. Hardware
  AV1 is selected only after public session/profile probing and a short
  readback; otherwise only an admitted libaom backend may run. Unsupported
  profile, missing muxer, cancellation or failed readback publishes no partial
  output and may only offer, never auto-select, an HEVC alternative.
- Focused proof starts with `MediaIngestCodecPolicyTests`,
  `MediaCodecAV1OutputPolicyTests`, independent encoded-container readback,
  permissive dependency/private-symbol audits, cache/cancellation tests and
  physical frame, PTS, color, audio, memory and thermal evidence.

## AI Settings boundary (`AI8S4M2Q7V`, local translation actions)

`AI8S4M2Q7V` exposes provider truth plus approved local translation model
install/delete actions while unsupported remote execution stays fail-closed:

- `ios/Taption/Core/Release/AI/AIProviderCapabilityRegistry.swift` is UI-free.
  It declares provider-neutral capabilities and truthful availability for Apple
  Foundation Models, a downloaded local LLM, ChatGPT/OpenAI, Gemini and later
  approved providers; it does not execute a provider, download a model, hold
  credentials or send network requests.
- `ios/Taption/UI/Release/Features/AISettings/AISettingsState.swift` and
  `AISettingsCoordinator.swift` own immutable provider rows and ephemeral
  presentation state. `AISettingsModelPresentation.swift` and
  `AISettingsProviderModelActionsView.swift` adapt the existing model installer
  without creating a second model store.
- `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+AISettings.swift`
  is the localized presentation adapter. It exposes stable section, provider
  and capability accessibility identifiers and only the admitted local-model
  lifecycle actions.
- `ios/TaptionTests/UI/AISettingsContractTests.swift` owns the focused registry,
  state/coordinator, category-order, read-only source and localization-catalog
  proof.
- `Packages/TaptionSpeechRuntimeKit/LocalLLM/` owns approved artifact metadata,
  checksum verification, install/delete state, MLX model execution and memory
  release. `Core/Release/AI/LocalLLMTranslationRuntime.swift` is only the
  subtitle request/result adapter. No secret store or AI-owned
  `ContentViewModel` state machine is introduced.

This boundary composes the existing translation-track and subtitle-proofreading
owners. Local Qwen inference and explicit user-driven stable-ID JSON exchange
are admitted; credentials, embedded web sessions, automatic remote requests and
media transfer remain prohibited.

## Word-only correction learning boundary (`COR004F310`)

- `WordCorrectionLearningPolicy` owns bounded word alignment, strict rule admission,
  language equivalence and immutable original-recognition cue identities.
- `WordCorrectionLearningCoordinator` owns original snapshots, O(1) human edit
  drafts and cancellable review. Row/timeline draft flushes are the commit seam;
  document `didSet`, structural edits and Undo/Redo do not teach correction rules.
- `CorrectionSuggestionPersistence` owns distinct-cue evidence, current-list
  dismissal and revision-gated registration. Legacy counts cannot qualify for
  automatic registration. Three distinct cues and local Apple model approval are
  required; unavailable/failed reviews remain advisory.
- `WordCorrectionNoteStore` serializes mutations and merges settings draft deltas
  with concurrent registrations. Conflicts and replacement chains are not admitted
  automatically. Legacy rules remain stored; automatic application uses word rules.
- `WordCorrectionGlossary` (`CMP-008`) owns pure CSV/TXT `wrong,preferred[,language]`
  parsing, the import preview (new, duplicate, rejected lines; phrase, substring,
  deletion and conflict lines are reported, never applied) and the export of
  lossless whole-word rules. It holds no state and never touches the store. The
  editor view model keeps the pending file and merges previewed rules through
  its existing draft: Settings Save/Cancel (`defersPersistence`) or
  `WordCorrectionNoteStore.saveChanges`, which re-admits each rule against the
  latest stored note and never overwrites a concurrently registered rule. Import
  adds manual whole-word rules without learning evidence; queue runs keep their
  frozen note. File pickers live in `WordCorrectionNoteEditorView`;
  `WordCorrectionGlossaryDocument` is the export document only.
- `WordCorrectionNoteEditorViewModel` owns accepted-rule drafts. Acceptance hides
  the suggestion only in the draft until parent commit succeeds; cancel, failed
  save and removal before commit preserve its durable observation evidence.
  Its value `applicationNote` snapshot feeds explicit re-apply through Settings/
  Canvas callbacks. The existing revision-gated applier owns the caption mutation
  and one Undo; taking that snapshot never commits the note draft.
- `WordCorrectionAppleReviewRuntime` owns bounded local Foundation Models review
  without external transport. Recognition/export/interaction take priority.
- `FinalierProjectStore` publishes the optional original recognition asset as a
  blob of the same generation. Missing/invalid originals disable document learning. Group
  checkpoints copy the same asset. Queue settings freeze the correction note and
  automatic-application preference; new rules do not change an in-flight batch.
- The narrow document bridge installs a newly approved rule with one text Undo.

## Subtitle Learning and local training boundary (`AL8R4M2Q7V`)

Subtitle Learning is a feature-owned proposal and artifact workflow. It does
not make the existing deterministic policy fitter an LLM trainer, and it never
mutates canonical subtitle text, timing, speaker identity, style or project
data as a side effect of training.

- `Packages/TaptionSubtitleLearningKit/` owns the Foundation-only feature,
  dataset, job, fitted-policy and signed-artifact contracts. Dataset manifests
  preserve source identity, language, media/FPS/timebase validation,
  ground-truth eligibility, weak-data labels and source-disjoint
  train/validation/test splits. Job values own generation, cancellation,
  interruption and terminal status; artifact storage owns deterministic
  descriptor/provenance, atomic publication, SHA-256 and signature checks,
  held-out metrics, activation and explicit Remove/Reset.
- `UI/Release/SubtitleLearning/` owns Settings presentation and the app
  coordinator. `Core/Common/SubtitleLearning/` retains only app-model adapters,
  guidance and lint/runtime composition. `ContentViewModel` may provide an
  immutable current-project snapshot and apply a reviewed proposal only; it
  does not duplicate the package dataset, job, policy or artifact state.
- The package imports `TaptionSubtitlePolicy` for the existing deterministic
  policy values and imports no SwiftUI, UIKit, AVFoundation, Photos, iCloud,
  provider secret or app model. It rejects incompatible or unsigned release
  artifacts and leaves the active artifact unchanged after a failed job.
  Legacy learning files are never decoded into this schema.
- `tools/subtitle_learning_trainer/` is the Mac-local trainer boundary. Its
  `prepare`, `train`, `verify` and `package` commands consume bounded JSONL or
  the iPad's exported dataset manifest and emit one signed manifest covering
  Style Policy, Boundary/Timing and the optional real LLM Adapter. `package`
  verifies that manifest first, then emits the app import envelope (using a
  deterministic ZIP for multi-file adapters). The initial pinned Qwen3 MLX
  models and adapter format are recorded in the speech-AI research matrix.
  The trainer is offline by default, has no network server, and must fail
  closed when model revision, license, artifact hash or held-out validation
  evidence is absent.
- Style Policy is a deterministic statistical fit; Boundary and Timing is a
  separate lightweight supervised proposal model whose outputs are clamped by
  the existing frame-native subtitle boundary/finalization owners. A real LLM
  LoRA/PEFT adapter is trained or imported only on the approved Mac pipeline;
  iPad selects/validates data and activates a compatible signed result. The
  adapter must not claim to learn video timing from text examples.
- Current Project, Files and Photos Album are distinct dataset sources.
  PhotosPicker may select videos, while subtitle/project pairing comes from
  Files unless a validated Taption project association exists. Security-scoped
  access, iCloud retrieval, cancellation cleanup, storage checks and explicit
  external-transfer consent belong to the feature-owned dataset/job lifecycle.

Focused proof starts with trainer prepare/train/verify tests using tiny local
fixtures, dataset validation and source-disjoint holdout tests, artifact
signature/hash and rollback tests, and then separate iPad UI/device and
runtime evidence. No external backend, new model package or iPad LLM training
claim is admitted by this boundary alone.

## Subtitle proofreading boundary

- `Core/Engine/Policy/SubtitleProofreadingPolicy.swift` owns Unicode-safe word
  range validation and replacement. It never estimates a character from row
  width, mutates subtitle timing or imports UI frameworks.
- `Core/Release/Speech/SubtitleProofreadingRuntime.swift` owns immediate local
  word candidates and the optional on-device Foundation Models sentence
  request. Unsupported or unavailable Apple Intelligence is an explicit
  presentation state; there is no network fallback and subtitle text is never
  logged.
- `UI/Release/Features/SubtitleProofreading/SubtitleProofreadingScanCoordinator.swift`
  owns the bounded post-generation scan job, immutable final-cue snapshot,
  generation cancellation and revision-keyed transient finding cache. The Auto
  Caption final-publication owner may submit finalized non-gap cue IDs and text,
  but `ContentViewModel` never owns the scan task, provider session or findings.
  A progressive packet, newer generation, source/project replacement, text
  edit, cancellation or memory pressure invalidates stale work with zero
  document mutation.
- Automatic scan findings come only from deterministic rules and
  `UITextChecker`, which can return exact UTF-16 word ranges and actionable
  replacements without sending data off device. The existing capability-gated
  Apple Foundation Models request remains an on-demand sentence provider after
  a marked word is opened. A separately selectable local-LLM provider must be
  injected through this owner and fails closed unless `AI8R4M2Q7V` has admitted
  its exact runtime, weights, quantization, license, checksum, storage/deletion,
  memory, thermal and cancellation contract; no second model copy or network
  fallback is allowed.
- `UI/Release/Features/SubtitleProofreading/SubtitleProofreadingCoordinator.swift`
  owns exactly one transient session: segment ID, source revision/text, UTF-16
  range, glyph anchor, language, candidates, request generation and task
  cancellation. Row/source changes discard stale results and nothing is
  persisted.
- The subtitle editor draws theme-resolved destructive-red waves only under
  validated finding ranges in the normal row and active UIKit editor. A marked
  glyph single tap opens the existing coordinator with the finding candidates;
  unmarked single tap, unmarked double tap, row/chrome actions, whitespace,
  punctuation and gap behavior remain unchanged. These waves are derived editor
  chrome and never enter player, Clip Edit, project data or export snapshots.
- Accepting a candidate routes one complete replacement through the existing
  `updateSubtitleText` bridge, which remains the sole visible document,
  Undo and save owner. Timing, speaker/avatar metadata and every other row are
  unchanged.

## Find and Replace and previewed text clean-up boundary (`CMP015C` B)

- `Core/Engine/Policy/SubtitleEditorSearchPolicy.swift` owns search options
  (case-sensitive, whole-word), the match rule, the immutable replacement plan
  (`SubtitleTextReplacementPlan`, one `SubtitleBulkTextEdit` per changed cue) and
  the shared `SubtitleBulkTextEdit` value. Whole word means no Unicode letter or
  digit on either side, the same rule as Correction Notes word rules, so a
  Hangul stem followed directly by a particle is not a whole-word hit. Matching
  is canonical-equivalence aware (composed and decomposed Hangul match each
  other, a query never matches half of a composed character). It is pure,
  `nonisolated`, text-only and imports no UI framework.
- `Core/Common/SubtitleLearning/SubtitleLintEngine+TextHygiene.swift` owns the
  text-hygiene rule set (`SubtitleTextHygieneRule`) and proposals
  (`SubtitleTextHygienePolicy`). Rules never change timing, ids, speakers or the
  number of lines, skip gap rows, and are idempotent by construction. Whitespace
  rules ship ON; the two punctuation rules (ellipsis form, line-end period/comma)
  ship OFF until the owner reviews the style copy. No model, no network, and it
  never runs on its own: only the clean-up panel invokes it.
- `UI/Release/ContentViewModel+SubtitleBulkTextEdit.swift` owns the single
  mutation seam `applySubtitleBulkTextEdits(_:kind:)` and the
  `SubtitleBulkTextEditBridge` environment value. One call is one text
  transaction and exactly one Undo step; a cue is rewritten only while its text
  still equals the edit's `beforeText` (gap, composing, unknown, repeated and
  stale cues are skipped, never overwritten); nothing is published or
  registered when nothing applies. It never stages correction-note evidence and
  logs counts only. `ContentViewModel` composes the seam but owns no search,
  replacement or clean-up state.
- `UI/Release/SubtitleEditorSearchReplaceControls.swift` and
  `SubtitleBulkEditCopy.swift` own the overlay controls (option chips, replacement
  field, per-row Replace, Replace All, the clean-up preview with per-row
  checkboxes) and their `Language/screens/cmp_b.json` copy. Their state is
  presentation-local to the search overlay and discarded when it closes.
  Replace and Clean Up appear only when the document host injects the bridge and
  editing is allowed; search options work without it.

## Target app composition

Grow the app through independently testable owners rather than additional
shared mutable `ContentViewModel` state. Introduce only the owners needed by an
approved feature, using this target composition as the direction:

```text
AppCoordinator
├── ProjectStore
├── MediaStore
├── TimelineStore
├── TranscriptStore
├── SubtitleStore
├── SpeechAnalysisStore
├── SpeakerStore
├── StyleStore
└── ExportStore
```

- Stores own domain state and mutations through explicit commands.
- Cross-feature reads use immutable snapshots with a named generation.
- Cross-feature writes route through the destination owner's command API.
- A presentation packet may combine snapshots for one screen, but it may not
  become a second mutable document.
- Transcript, Subtitle, Script, Translation, edit decisions, Voice Clip and
  Word Motion remain separate domain meanings even when one derives another.

Extract an existing responsibility only when an approved feature or reproduced
bug needs that boundary. Project persistence and canonical Transcript are the
first extraction candidates after current stabilization; do not start a
whole-app rewrite.

## Integration gate

A net-new feature is not ready to merge until:

1. `CODEMAP.md` names its owners and focused proof;
2. the feature can be tested without constructing unrelated app subsystems;
3. its app bridge contains composition and result application, not hidden
   feature state;
4. project-format changes have explicit compatibility and migration behavior;
5. disabling or removing the feature restores the prior workflow without stale
   tasks, caches or UI state;
6. source FPS, frames, subtitle timing, project data and export truth remain
   unchanged unless the owner explicitly approved that product-contract change.

## Clip Edit touch-widget mode boundary

The approved synchronization revision (`SYN907K001`, `CLP907K005`) is tracked
in `docs/ACTION_ITEMS.md` until implemented. Its target replaces the display-tick/lift-only
split below: the existing coordinator accepts an input source and exact project
frame, and publishes one revision to all mounted editor surfaces before the
input returns. Stable clip IDs and source-owned subtitle words/VAD remain the
prepared ownership data; only affected ranges are reprojected. Navigation never
implicitly reorders. A session-local Move toggle admits arrow-button reorder;
confirm remains the only durable document/Undo/save transaction. Missing word
alignment must preserve original text rather than clone it across preview slices.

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
completed before activation; their pending scope is owned by `docs/ACTION_ITEMS.md`.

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

- `UI/Release/Features/ClipReorderMode/` owns the SwiftUI presentation for one
  transient Clip Edit session: thumbnails, one tap-or-qualified-lift gesture
  lifecycle, scrolling subtitle rows, lower horizontal touchpad lane, footer,
  interruption handling and the `begin -> preview -> confirm/cancel` lifecycle.
- `Packages/TaptionCoreEngine/NLE/NLEClipEditSessionPolicy.swift` owns UI-free
  stable-ID selection, permutation, staged deletion, neighboring focus,
  exact-boundary subtitle slicing, transition-removal requests, reset/cancel
  and the final immutable diff. `NLEClipReorderModePolicy.swift` remains its
  allocation-aware permutation primitive. Neither imports UI frameworks,
  decodes media or mutates a project.
- `Core/Engine/NLE/NLEClipReorderModeEngineAdapter.swift` is the app-facing
  conversion seam. It forwards packaged snapshots and revision-checked moves
  without duplicating permutation policy.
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
- `NLEClipStripView.swift` limits ordinary clip-body input to selection and seek. Only
  the lower-left control in the last `TrackpadSpecialTouchAreaView.swift` row
  may enter reorder mode. Thumbnail drag/drop is owned entirely by the touch-widget
  overlay in `VideoTimelinePanels.swift`; all other touch-widget input is
  suppressed while the mode is active. The absolute landscape-editing frame
  uses the same overlay and suppression contract through
  `TimelineLandscapeEditingFrameControls.swift`.
- Clip thumbnails are asynchronous, bounded runtime presentation keyed by clip
  and media identity. They preserve each clip's source aspect ratio, bypass the
  shared path cache for local files, and refresh from the runtime-media revision
  if a source resolves or relinks while the mode is active. They are not project
  data. A bounded decoded-image cache feeds a stable-ID lifted overlay from
  gesture begin through release; the source slot remains reserved while nearby
  thumbnails retarget, so pointer movement never creates a blank dragged item.
- Canonical clip order, source ranges, source identity, subtitle projection and
  save/reopen continue through the existing NLE engine, subtitle projection and
  `FinalierProjectStore`. `NLEClipEditProjectionCache` is the UI-free,
  frame-only immutable runtime value: it validates one canonical clip/subtitle
  topology and precomputes stable clip slots plus source-local subtitle pieces
  for linear reorder materialization. `AISSProjectNLEClipEditCacheStore` owns its
  rebuildable project asset under `<project>.assets/`, including schema,
  canonical FCPXML/SRT binding, rational FPS, source/runtime identity, bounded
  decode, SHA-256 readback and payload-first/manifest-last atomic publication.
  Missing, stale, corrupt or interrupted assets are cache misses; canonical
  project open remains authoritative and the last valid project generation is
  never deleted. `ContentViewModel+NLEProgressiveClipAnalysis.swift` prepares
  one cache only after the final cut-analysis edit batch, never for progressive
  boundaries; `ContentViewModel+FCPXMLSave.swift` persists it only after the
  matching canonical save, and project open hydrates it after canonical arrays
  have been validated. AV media, proxies, thumbnails and UI state never enter
  this asset.
- The 240 Hz pointer owner mutates only the stable-ID permutation and publishes
  the selected/dragged thumbnail state synchronously. The scene display tick
  consumes only the newest order through the prebuilt clip layout; subtitle and
  VAD plans remain untouched until lift. It must not call the durable package
  `confirm`, scan every subtitle by every clip, refresh the canonical timeline
  cache, rebuild AVComposition, write Undo or save. Subtitle/VAD materialization
  and at most one player rebuild happen when the lift settles; Confirm remains
  the single document/Undo/save transaction. Bounded runtime diagnostics record
  real touch and display p50/p95/max/count without publishing per-sample state.
- Focused proof starts with package session/permutation/slicing and adversarial
  cache-projection tests, project-cache round-trip/corruption/interruption tests,
  a production coordinator-to-model `300` clip / `1,000` subtitle performance
  lane requiring pointer p50/p95/max within `4.167 ms` and zero canonical cache,
  composition, Undo or save work in that callback, then one-transaction
  ContentViewModel tests, touch-widget suppression/layout and Simulator plus
  physical portrait/landscape selection, seek, scroll, drag, delete, reset,
  cancel, confirm and save/reopen verification.

## Editing package extraction boundary

- `Packages/TaptionCoreEngine/SubtitleEditing/` owns the immutable UI-free
  subtitle interaction session, presentation delta, overwrite resolution,
  shared-seam decision and commit plan. Inputs and outputs are frame-native and
  `Sendable`; app subtitle models and native pointer coordinates do not cross
  this boundary.
- `PackagedSubtitleEditModeDecisionPolicy` owns only pencil/F2 edit-entry
  decisions and declares playback, zoom, recenter and commit intent. Keyboard
  prewarming, responder acquisition, Pencil touch filtering, SwiftUI mounting,
  diagnostics, document mutation, Undo and autosave remain in the app.
- The app engine adapter converts package DTOs once. It may forward a package
  result but must not retain a second executable copy of the state transition
  or overwrite policy.
- Focused proof starts with package session/controller and edit-entry tests,
  then app conversion, stale-revision, input-scene and callback-publication
  tests.

## Subtitle video-output package boundary

- `Packages/TaptionSubtitlePolicy/` owns the sole immutable render/canvas plan
  for style preview, player, fullscreen, transparent subtitle video and burned
  video. App and output adapters may rasterize the plan but may not calculate
  independent font size, placement, background, avatar or safety margins.
- Source package `Packages/TaptionVideoOutputKit/` owns app-independent DTOs,
  ordered half-open overlay layers, frame append/buffer bounds, source-fidelity
  encoding decisions, thermal scheduling and the required-hardware
  AVFoundation/Core Image/Metal/VideoToolbox runtime. It depends on
  `TaptionSubtitlePolicy` and never imports the app, SwiftUI, app settings,
  project stores or localized copy.
- App export bridges own menus, security-scoped URLs, project snapshot
  conversion, progress/status publication, Photos/share delivery and cleanup.
  Unsupported output fails before a destination file is created; no software
  encoder or export-session fallback is permitted.
- `VideoOutputSamplePipeline` owns bounded immutable in-flight pixels, ordered
  encoder callback consumption, writer backpressure and final drain. Transparent
  output uses at most three frames and a 64 MiB input-pixel budget (one-frame
  floor for larger canvases); encoder-internal allocations remain separate.
  The app renderer shares canonical drawing with still/burned overlays and
  draws transparent output directly into BGRA storage without an intermediate
  CGImage. Source FPS, sparse timestamps, alpha and explicit track end remain
  unchanged; completion is published only after mux and writer finalization.
- Focused proof starts with SubtitlePolicy geometry parity, then package
  overlay/append/encoding/thermal/hardware tests, public consumer and import
  boundaries, app export adapters, serialized generic build and separate
  physical H.264/HEVC/alpha parity.

## Background burned-video export boundary (`BGR920A001`)

- `Core/Release/Export/BackgroundBurnedExportJobStore.swift` owns only the
  versioned Codable job snapshot, durable state, immutable input references,
  atomic chunk publication and recovery validation. Job payloads are app
  support data, excluded from cache eviction and backed up only according to
  the export-workspace policy; it does not modify project schema.
- `UI/Release/Features/BackgroundBurnedExport/BackgroundBurnedExportCoordinator.swift`
  owns one app-wide output job, run-generation admission, target-project lock,
  pause/resume/cancel ordering, app-relaunch recovery and the separate OS
  continued-processing/GPU capability adapter. It does not share analysis job
  state or move rendering policy into `ContentViewModel`.
- `ContentViewModel+BackgroundBurnedExport.swift` captures the export request
  once and bridges the coordinator to the existing project/media APIs. Runtime
  AVFoundation objects are never persisted: source media, clip/frame mapping,
  transitions, audio mapping, captions, style, canvas and reference width must
  be frozen into a reopenable local snapshot before the job becomes resumable.
- `BurnedSubtitleVideoExportRenderer.swift` owns frame-range rendering and
  continuous timeline audio; `AV1WebMExportCoordinator.swift` owns WebM packet
  assembly. Video chunks publish atomically only after encoder/writer close,
  frame-range/count and format validation. AAC/Opus remain one continuous
  stream; incomplete audio or assembly restarts only that stage.
- App-root presentation owns the persistent small progress indicator and
  detail controls. Localization and semantic theme tokens remain the UI
  owners. Photos/file delivery retains the completed output until the result
  state is durable.
- Focused proof covers job-store crash points, single-job/project-lock state,
  stale run-generation callbacks, user/system pause precedence, chunk boundary
  content, continuous audio/priming, MP4/MOV/WebM reassembly and output
  delivery. Physical iPad/iPhone background and screen-lock behavior remains a
  separate gate; unsupported GPU/OS paths pause at a safe boundary.

## Continued analysis task outcome boundary

- `Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift` owns
  task-identifier-scoped terminal outcomes for late operating-system callbacks.
  Known success publishes completed progress, known failure reports failure,
  and unknown completion does not claim 100% progress. Stale callbacks cannot
  attach to or expire another analysis session.
- Focused proof: `ContinuedAnalysisTaskCoordinatorTests`, including
  `lateTaskCompletionUsesKnownTerminalOutcome()` and
  `staleSystemTaskCannotAttachToOrExpireAnotherAnalysisSession()`.

## Smart-cut (lossless) cut-video export boundary (`LLC929F253`)

- `Core/Release/Export/SmartCut/SmartCutVideoExporter.swift` owns the
  AVFoundation/VideoToolbox engine: source sample table, whole-GOP copy plan,
  container media-to-presentation PTS/DTS mapping, cut-GOP re-encode with
  keyframe decoder preroll, ready-track interleaving, sample-exact Float32 PCM
  audio and the soft `tx3g` subtitle track. Decoder preroll is trimmed before
  writing; reader failures never become silent successful exports. A delayed
  audio track's intentional silence is emitted in bounded chunks. Original
  sample rate/channel count are retained; mixed audio formats and non-linear
  compressed edit mappings are rejected. It holds no app or project state.
- `Core/Release/Export/SmartCut/SmartCutTimelineRequestBuilder.swift` owns the
  timeline contract: main-track video clips back to back from frame 0 with no
  gaps or overlaps, frame-exact source/output times, and cue extraction.
  Output boundaries use the explicit project timeline FPS; source boundaries
  use each source FPS. Exact rational duration equality rejects implicit
  retiming, invalid rates and overflow before an export can start.
  Transitions and filler are rejected by the caller before export.
- `Core/Release/Export/SmartCut/SmartCutExportNameStore.swift` owns persisted,
  actor-serialized `<source>_cut_01.mov` ordinal reservations. Reservations
  survive cancellation and restart; existing staging names are skipped and
  the engine refuses to overwrite an existing file. Filename sanitation and
  the bounded Unicode stem remain in the request builder. External Files
  delivery still uses the existing user-mediated destination flow.
- `ContentViewModel+ExportVideo.swift` only resolves runtime assets and reuses
  the shared export session, progress popup and Photos/file delivery; it adds
  no stored state. GPL LosslessCut/FFmpeg code is not used, only the technique.
- Lossless means bit-exact copied video GOPs and no additional lossy audio
  encode. Re-encoded video at arbitrary frame cuts is not bit-exact source
  video; do not describe every smart-cut output as fully lossless.
- Focused proof: generated H.264/HEVC B-frame frame-ID/PCM/packet-hash oracle,
  30-minute minute cuts, reordered/deleted clips, filename reservations,
  subtitle track and builder mapping tests (`LLC003S297`). Physical playback in
  Photos/QuickTime/Final Cut and device timing remain separate gates.

## Subtitle move-mode boundary

- `UI/Release/Features/SubtitleMoveMode/SubtitleMoveModeCoordinator.swift`
  owns the transient sibling-button chord state, mode entry/exit/cancel
  lifecycle and accelerated directional preview schedule. It owns no project
  data or document mutation.
- `UX/Release/SubtitleFrameTrackGestureManager+Move.swift` remains the live
  frame/reorder owner. The app bridge supplies the immutable subtitle and
  playhead snapshot for each callback; the existing release path applies one
  document, Undo and save transaction.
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
  transition kind: stable identity, video blend strategy, timeline mask and
  standard interchange identity. App adapters convert those immutable values
  into AVFoundation, SwiftUI and FCPXML operations without maintaining a
  second effect switch. Adding a future public kind is incomplete until the
  package registry, editor label, renderer materializer, interchange mapping
  and focused tests all compile and pass.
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
  `NLEClipStripView.swift` and `WaveformPanelView.swift` project an accepted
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
  effects remain hard cuts and are reported at the presentation boundary.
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

## Unified subtitle rendering boundary

- `Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleRendering.swift`
  owns one immutable authored-style input
  and one immutable layout/raster plan. The plan resolves the canonical
  3840px-wide 4K/16:9 reference canvas, rounded horizontal-width scale,
  line/background/speaker geometry and glyph/effect safety insets. It has no
  SwiftUI, CoreText, AVFoundation, project or device dependency.
- Style preview, editor player, fullscreen, subtitle-only video and burned
  video must all request this same plan. The preview treats its visible frame
  width as 100%; every other surface supplies its actual visible or output
  width and aspect crop. No consumer may independently scale fonts, padding,
  corner radii, outline, shadow, spacing or speaker/avatar geometry.
- App adapters may resolve platform fonts and colors, draw the returned plan,
  cache rasters and composite media. Raster allocation must include the
  package-provided ascender, descender, outline, shadow and antialias safety
  margins before any final canvas crop. Speaker/avatar data remains optional
  input and is included only by the consumer that requests it.
- Authored style and existing project persistence remain unchanged. Focused
  proof compares normalized geometry and pixel bounds across preview, normal
  player, fullscreen, subtitle-only and burned output for every supported
  aspect ratio, including top-edge ascenders and maximum outline/shadow.

## Circular editor touch arbitration boundary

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

## Raw STT snapshot derivative boundary

- The speech coordinator captures STT1 and STT2 before selective merge,
  language packaging or editable subtitle publication. A managed-project
  derivative writer atomically stores each available snapshot as
  `<sanitized-video-stem>_stt1.srt` or `_stt2.srt` using the recognition
  source-time values rounded to exact SRT milliseconds and UTF-8 formatting.
- These SRT files are local diagnostic/recovery derivatives. They never replace
  the transcript snapshot, source subtitle store or editable project truth;
  failed derivative writes are reported without discarding a successful
  recognition result. File contents are not written to logs.
- A repeated recognition for the same media stem atomically replaces that
  lane's prior snapshot, and snapshot files follow the managed project's
  lifecycle. Older projects require no migration because the files are optional
  derivatives.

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

## Subtitle overlay presentation boundary

- `SubtitleStyleSettings` owns the persisted authored background width and
  height. The optional height decodes as `0` for legacy projects and remains
  independent from background margin; `SubtitleStylePopupView` owns the draft
  controls and commits both values through the existing style transaction.
- `SubtitleOverlayPresentationMetrics.swift` owns the canonical horizontal
  width projection. The style preview treats the configured video width as
  100% of its preview frame, while the editor player uses the visible video
  width and fullscreen uses the fullscreen video width. Text, background,
  outline, shadow, spacing and avatar metrics use that same rounded scale;
  placement and clipping continue to share the source/project canvas plan.
- `StyledSubtitleTextView.swift` and `SubtitleVideoExportRenderer.swift`
  consume the projected background width and height so preview, player,
  fullscreen and burned output preserve the same authored appearance.

## Ordered export-overlay and hardware-encoding boundary

- `Core/Release/Export/ExportOverlayComposition.swift` owns one immutable
  canvas plus ordered timed layers. Every layer carries stable identity, a
  half-open frame range, canvas geometry, opacity and z-order. The initial
  subtitle adapter declares text, background and avatar components; adding a
  sticker, free-text or video adapter may add layer payloads but must not
  replace the composition coordinator or alter canonical subtitle timing.
- Subtitle-only export starts with a transparent canvas at the selected project
  resolution and aspect ratio. Burned export starts with the transformed video
  frame at that same canvas. Both consume the same subtitle raster geometry and
  ordered-layer plan, so alpha output, preview, fullscreen and burned placement
  cannot derive separate coordinates.
- `BurnedSubtitleVideoEncodingPolicy.swift` scans every contributing source and
  derives one effective codec/profile/bit-depth/color/rate-control request from
  the highest-fidelity evidence. The selected canvas and frame-exact project FPS
  remain authoritative; missing source evidence cannot promote SDR to HDR,
  eight-bit to ten-bit or a low-resolution source to higher source quality.
- The final encoder is a required-hardware VideoToolbox session. The exact
  codec, profile, color and alpha configuration is prepared and its effective
  hardware flag and encoder identifier are read before an output file is
  created. An unsupported configuration is a localized blocking result; there
  is no software-capable encoder, AVAssetWriter codec fallback or
  AVAssetExportSession fallback.
- `TaptionEncoderHardwarePipelinePolicy` and
  `BurnedSubtitleVideoDirectEncoder` own the bounded asynchronous compression
  handoff shared by burned and transparent-alpha output. Its scheduling values
  are adopted from the owner's first-party Taption Encoder repository at the
  recorded revision in the encoding-optimization audit. Studio continues to
  own quality selection, layer composition, HDR/color/alpha, audio, thermal
  response and positive hardware confirmation; no Taption Encoder UI, ads,
  software codec or third-party binary enters this boundary.
- Burned and flattened final H.264/HEVC output use one immutable internal
  `fast_hardware` performance mode. The direct encoder must have Apple's
  speed-priority property accepted before any output workspace is created;
  failure remains a blocking hardware-unavailable result. The mode does not
  change the selected canvas, project FPS, source-derived codec/profile/bit
  depth/bitrate/color or audio path, and it has no project persistence or UI
  state. Transparent HEVC-alpha subtitle output remains on the existing
  quality-preserving mode.
- Focused proof starts with overlay ordering/activation and canvas tests,
  adaptive mixed-source policy tests, required-hardware failure tests and
  subtitle preview/export parity, followed by physical H.264, HEVC and
  HEVC-with-alpha output evidence.

## Subtitle translation-track ownership

- `Core/Common/SubtitleTranslation/SubtitleTranslationProposal.swift` owns the
  provider-neutral immutable request/proposal seam. It binds request and
  generation IDs, source revision/language, target/style/provider and the exact
  non-gap source snapshot, then rejects missing, duplicate, extra, reordered,
  stale or blank cue results before a translated track can be built. It owns no
  provider transport, credentials, canonical mutation or partial publication.
- `Core/Common/SubtitleTranslation/SubtitleTranslationTrack.swift` owns the
  immutable source-track ID/revision, stable cue IDs, exact source timing and
  speaker/avatar metadata, translated text, output style, source/target BCP-47
  tags, provider provenance and stale state. A translated track never rewrites
  the canonical source subtitle array.
- `SubtitleTranslationTrackStore.swift` owns the versioned, checksum-validated,
  atomically published project sidecar. Saving or regenerating one target
  replaces only that target; reopening restores all completed tracks and the
  selected preview identity without creating a second cache domain.
- `Core/Release/Translation/AppleSubtitleTranslationProvider.swift` owns the
  Apple `LanguageAvailability` and bounded `TranslationSession` batch adapter.
  `UI/Release/Features/SubtitleTranslation/AutoCaptionTranslationCoordinator.swift`
  owns generation, target progress, cancellation, partial failure and immutable
  source-revision validation. The SwiftUI host owns each `TranslationSession`;
  neither the provider session nor multi-language job state belongs to
  `ContentViewModel`.
- `ContentViewModel+SubtitleTranslation.swift` is a bridge only: it snapshots
  current non-gap subtitles and known language provenance, accepts a fully
  validated coordinator result, selects an active translated presentation, and
  forwards project save/open/export to the dedicated owners. Source edits mark
  prior tracks stale before they can be displayed or exported.
- `SubtitleTranslationSRTExporter.swift` owns translated-only and
  translation-first/original-in-parentheses rendering, exact source cue order
  and timecodes, localized filename suffixes, UTF-8 validation, collision
  rejection and atomic multi-document planning.
- `LocalQwenSubtitleTranslationAdapter.swift` owns actor-isolated downloaded
  Qwen inference, progress, cancellation, provenance and proposal validation;
  `AITranslationProviderCoordinator.swift` owns model lifecycle and transient
  provider state without becoming a document store.
- `SubtitleTranslationExternalAIInterchange.swift` owns bounded UTF-8 JSON with
  exact cue ID/order/source echo and revision validation. Copy, paste, preview
  and Apply are separate explicit user actions; no credential, browser session,
  network transport, audio or media is accessed.

## Auto Caption start-power boundary

- `TaptionSpeechPolicy/AutoCaptionPowerRunPolicy.swift` owns the UI-free power
  route and effective cut-analysis precision. Recognition, including STT2,
  starts independently of battery state. Foreground cut analysis requires
  external power; independent caption-queue workers continue on battery or
  unknown power with localized warning presentation owned by the queue adapter.
  Thermal, memory and execution-expiration admission still applies.
- Recognition and combined-run coordinators receive immutable authorization
  and log requested/effective precision plus the actual power route. This gate
  does not clamp the stored preference or mutate existing canonical boundaries.

## Audio enhancement boundary (`NF8R4M2Q7V`, `NR8R4M2Q7V`, `DFNOUT0903`, P2 project-store foundation)

The Noise Filter/Clear Voice slice owns a separate project audio derivative;
it never rewrites or deletes the original media audio. Original/filtered selection
auditions a matching derivative without committing it; explicit VAD start prepares
and applies the enabled chain before analysis (`VAD908D001`). Its current engine scope is limited to the already
admitted WebRTC APM and an independently authored Taption Clear Voice. The
historically researched DeepFilterNet path is explicitly excluded from the
current product and release scope: it must not be bundled, fetched, referenced
or exposed, and no third-party model or substitute is implied by this boundary.

- `Core/Release/AudioEnhancement/AudioEnhancementEngine.swift` owns the current
  immutable WebRTC APM engine identity/settings, interleaved 1...8-channel and
  16/32/48 kHz admission, bounded 10 ms per-channel PCM processing, source-order
  reinterleaving, progress and generation/cancellation rejection. It preserves
  the admitted interleaved sample count and frame duration, reports input/output
  metrics and declared algorithmic delay, and does not own project audio
  selection or reopen.
- `AudioEnhancementALACDerivativeStore.swift` owns original-file checksum
  verification, temporary lossless ALAC `.m4a` encoding, exact sample/format
  readback and generation-checked atomic publication. Its metadata records the
  media/track/revision identity, exact settings, channel layout, algorithmic
  delay, engine pin, signal metrics and both file checksums. The snapshot hash
  is checked before processing and the source is checked again before publish.
- `Core/Common/Project/AudioEnhancementAssetStore.swift` is the UI-free project
  derivative owner. It keys storage by the full source identity, validates the
  rendered payload and source again, publishes a generation-named payload plus
  manifest atomically under the active run token, restores fail-closed, supports
  original/enhanced selection, replacement and source-scoped removal, and
  rejects stale/cancelled runs, tampering, unsafe symlink paths and invalid
  channel-layout or delay metadata. Store-owned temporary, tombstone and
  superseded payloads are cleaned only inside its managed namespace.
- The current runtime preserves admitted channel count, interleaved source order,
  sample count, frame duration, channel layout and declared delay by running one
  mono WebRTC APM adapter per channel. WebRTC APM and independently authored
  Taption Clear Voice are the only current engine identities; DeepFilterNet is
  explicitly excluded from product and release scope. No unavailable engine may
  silently fall back to another one. The earlier engine-only
  `taption.audio_enhancement_result.v1` metadata was never a persisted project
  format; project restore admits only the current exact metadata and otherwise
  fails closed without migration.
- `UI/Release/Features/AudioEnhancement/` owns independent engine draft controls,
  persisted preferences and presentation state. Both switches default Off;
  noise reduction and speech enhancement each range 1...10, default 5.
  `WaveformVADRunPopupView.swift` hosts them inside VAD; the existing VAD-only
  analysis compatibility toggle remains separate. When both engines are On,
  WebRTC APM precedes Taption Clear Voice on the same PCM source; disabled
  stages are skipped. The runtime preserves legacy single-engine settings and
  records the complete ordered settings in one final ALAC derivative.
  `ContentViewModel+AudioEnhancement.swift` is a composition bridge to player,
  waveform, VAD, Auto Caption, speaker and export owners; it is not the filter
  state machine, job, cache or persistence owner.
- The existing `WebRTCAPMNoiseSuppressor.swift` remains both the admitted P1
  engine adapter and the existing VAD-analysis compatibility adapter. New
  dependencies, model weights, notices and visible strings require their own
  license/artifact/localization review before integration. Taption Clear Voice
  remains independently authored and requires its own algorithm/artifact,
  quality and device-resource admission before shipping.
- Focused tests cover PCM determinism, interleaved channel/frame
  preservation, ALAC readback, original immutability, source/hash binding,
  atomic replacement, project restore/bypass, generation cancellation, stale
  source rejection, payload tampering and symlink containment. The project
  preview/VAD-start/reopen bridge and player route consume the validated store.
  Standalone and combined VAD starts await the enabled filter chain; audition
  does not commit selection, and disabled chains use the original. Preview and
  VAD intent tasks are independent and reject cancelled or changed inputs.
  Physical quality, background/low-space handling and Korean/English device
  resource proof remain separate gates; UI exposure alone proves neither.

## Thermal workload ladder (`THM018`)

- `Core/Common/Utilities/ThermalWorkloadPolicy.swift` is the single owner of
  how heat changes work. Owner rule (2026-10-18): a thermal warning never slows
  work; only the truly dangerous level lowers performance, and the work keeps
  running. The ladder is `.nominal`/`.fair` = full speed, `.serious` = full
  speed plus an optional notice, `.critical` = degraded but running. Pausing is
  the last resort after `criticalPauseEscalationSeconds` (90 s) of continuous
  `.critical`; owners that cannot pause cancel safely after
  `criticalCancelEscalationSeconds` (300 s). Paused work resumes as soon as the
  device leaves `.critical`. Memory pressure, Low Power Mode, battery and
  background-expiration gates are unchanged and stay with their owners.
- Degradation knobs per workload at `.critical`: queue worker, Whisper
  recognition and cut analysis collapse the governor burst to one background
  worker, insert the 250 ms analysis checkpoint delay and refuse new optional
  work (STT2, ensemble, passive prewarm, local-LLM load, maximum-performance
  lane); the subtitle/burned export loops spend a 50 ms inter-frame delay on
  their existing 50% duty cycle; editor presentation and the transient device
  tier drop one step. The collection cut export has no inner pacing knob and
  relies on the cancel escalation alone.
- Consumers read the ladder instead of comparing against `.serious` or
  `.nominal`: `AdaptiveResourceBudgetPolicy`, `AdaptiveResourceRecoveryPolicy`
  (a retained critical constraint is expressed as `.critical` so hysteresis
  keeps the degraded rung), `BackgroundAnalysisCheckpointPolicy`,
  `DeviceResourceManager`, `VideoCutAnalysisExecutionPolicy`,
  `BurnedSubtitleVideoDeviceProfile`, `WhisperRecognitionEnsemblePlanner`,
  `WhisperRecognitionSTT2ExecutionPolicy`, the passive prewarm gate, the
  manual-analysis maximum-performance gate, `SubtitleVideoExportThermalNotice`
  (shown only while the export is actually paced), the two export render
  loops, `BatchCaptionQueueCoordinator` (pause after sustained critical) and
  the two collection output coordinators (`ThermalCancelEscalation`). The
  package policies `ExportThermalThrottlePolicy` and
  `SpeechRuntimeResourceGovernor`/`LocalLLMRuntime` cannot import the app and
  implement the same critical-only rule; `ThermalWorkloadPolicyTests` pins the
  parity, every state per workload, the escalation windows and a source
  contract that no app file keeps a private warning-level heat rule.

## Shared speech runtime package boundary (`RF4L8P2K7M`)

- `Packages/TaptionSpeechRuntimeKit/` owns the single WhisperKit/Core ML
  decoder request/result and progressive-window contracts, the MLX local-LLM
  runtime, model catalog/install integrity and lifecycle, decoding policies,
  and the memory/thermal/low-power governor. It imports no SwiftUI, UIKit
  screen, project document, Photos, iCloud or app view-model owner.
- `Decoder/SpeechRuntimePreparedModelCache.swift` coalesces same-path preparation
  and owns the single warm handle plus invalidation generations. Clearing a
  model or responding to memory pressure invalidates pending loads as well.
  A cancelled waiter cannot cancel another caller's shared load (`OPT010C370`).
  Removing the last waiter cancels the underlying preparation task, preserving
  cancellation/expiration propagation when no recognition request still owns it.
- `WhisperRecognitionCostMeter.swift` owns per-job runtime cost totals and unique
  completed publish-window IDs. Decoder calls (including retries/batches),
  checkpoints and callback packaging are counted where work occurs, not from
  replayed UI snapshots. Callback packaging overlaps transcription wall time;
  phase times are not additive. This transient meter is never persisted into a
  project. Model preparation wait and checksum time remain separate app handoff
  measurements. Passive prewarm skips hashing; recognition retains the existing
  whole-artifact hash step before decoding.
- `Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift` is the
  app-model composition adapter for the existing progressive packaging, STT2
  and timing policies. It delegates model download/integrity/delete, audio
  extraction and every WhisperKit decode/model-cache operation to the package.
  `ContentViewModel+*Recognition.swift` and speech screens request that adapter,
  publish progress/results and perform the existing one-shot canonical subtitle
  installation; they import no WhisperKit, MLX or Core ML runtime API.
- The package may use AVFoundation/Core ML and the pinned WhisperKit, MLX and
  tokenizer products for runtime work, but model files remain data-only,
  manifest/hash verified and stored by an injected container URL.
  Cancellation, background expiration, memory pressure and thermal changes
  fail or throttle explicitly without rewriting source FPS, word timing,
  subtitle text or project truth; heat throttles only at `.critical`
  (`THM018` ladder).
- `Packages/TaptionSpeechServerCore/` is not yet a runtime consumer and cannot
  claim Studio decoder parity. A future headless connection must depend on this
  package and use the same request/result and provenance contracts rather than
  copy or simplify the decoder.
- Extraction proceeds by moving one authoritative owner at a time and retaining
  only temporary source-compatible app aliases or value adapters. A phase is
  complete only when the old competing implementation is absent, focused
  package/app tests pass and the serialized app build succeeds.

## Headless Studio speech runtime boundary (`STU31RTM08`)

- `Packages/TaptionSpeechServerCore/` owns only UI-free request/result DTOs,
  provenance, canonical integer-frame cue conversion, cancellation and the
  ordered `VAD -> Whisper -> packaging/refinement` route. It must not own a
  second decoder, timing policy, model catalog or media renderer.
- A future concrete adapter must compose `TaptionSpeechRuntimeKit` with the
  host media adapter and shared subtitle refinement policy. Until that dependency
  and a real fixture are present, `TaptionSpeechServerCore` remains a contract
  package only and a copied or simplified server implementation cannot claim
  Studio parity.
- The macOS host owns process lifecycle, validated media/model paths, bounded
  progress transport and artifact publication. It does not mutate subtitle
  text/timing/style or silently select a different model. The iOS app remains
  a composition bridge to the same package and cannot keep a competing speech
  algorithm.
- Model artifacts and third-party licenses remain explicit inputs. WhisperKit
  (Argmax OSS), libfvad (BSD), and any bundled timing-model artifact must be
  recorded in provenance and the third-party notice before a preflight can
  pass. A missing or hash-mismatched model fails closed; it cannot return an
  empty or placeholder success.
- `FIX31ASR06` whisper.cpp remains a separately labeled fallback path. Its SRT
  output is useful for recovery only and is not evidence that the shared Studio
  route is connected.
- Focused proof is the package contract suite, extracted-runtime/unit tests,
  CLI preflight with a complete model manifest, then one real fixture proving
  non-empty SRT plus deterministic provenance/cache key and host media output.
  UI preview/style/export tests remain under their existing package owners.

## Editor test-support package boundary (`RF4L8P2K7M`)

- `Packages/TaptionEditorTestSupport/` owns only the DEBUG/test Foundation core
  for file-request decisions, run manifests and artifact mirroring, unattended
  preflight decisions, test-console run requests, Help screenshot scenario
  identities, editing-latency counters/statistics/presentation acceptance, and
  result/verdict folding. Its inputs and outputs stay deterministic and
  independently testable.
- `Taption/test/` keeps the actual device runner, media fixture resolution,
  diagnostics sampling, UIKit/Photos/AVFoundation interaction and test-console
  UI. Those adapters import the package only in DEBUG/test configurations; the
  package exposes no Release API or executable harness code.
- The package must not import the app module, SwiftUI, UIKit, Photos,
  AVFoundation, project state or editor UI. The app may translate package
  decisions into test-runner actions but must not duplicate their parsers or
  verdict rules.
- Focused proof is the package suite, existing Test Console model/request tests,
  the standalone `Taption Tests` app compile and a shipping-app compile.

## Shared media-foundation admission boundary (`RF4L8P2K7M`)

- No `TaptionMediaFoundationKit` is admitted yet. Asset identity, source
  metadata, frame/time values and validation currently have only app-owned
  consumers; extracting them now would create forwarding adapters without a
  second real package consumer.
- A package becomes admissible only when at least two existing package targets
  need the same immutable UI-free value or validation contract and neither can
  own it without a reverse dependency. AVAsset/AVPlayer, Photos, security-scoped
  URLs, project stores, caches, render sessions and UI remain excluded.
- Until that threshold is met, each media owner keeps its current behavior and
  exact frame/time semantics. A future extraction requires consumer evidence,
  dependency-graph reconciliation and parity tests before source moves.

## Sealed Cut Analysis source-refactor boundary (`RF4L8P2K7M`)

- The app routes through the verified sealed v1.3.4
  `TaptionCutAnalysisRuntime` binary. The v1.3.3 review source, source-file
  membership, aggregate source hash, annotated tag, controlled-4K accuracy
  evidence and cold-timing evidence remain historical source provenance;
  moving declarations between files changes that identity even when executable
  behavior is intended to remain equal.
- Large-file splitting in `TaptionCutAnalysisKit` therefore starts only as a
  separately versioned source candidate with a new annotated tag and the full
  accuracy, timing, API/ABI and binary-consumer seal. This refactor does not
  rewrite, retag or rebuild v1.3.3 and does not change the app runtime route.
- The app-side timeline, subtitle and view-model files may be split by owner
  without changing source FPS, frame truth, render order or public behavior;
  focused tests and a serialized app build are required after every split.

## Long-source cut analysis window boundary (`CUT010L369`)

- `Core/Release/Media/VideoCutAnalysisWindowedRunner.swift` owns the app-side
  window plan, temporary video compositions, sequential cache lifetime,
  original-frame result mapping and compact diagnostic/recovery aggregation.
  Sources above 4,096 frames use 4,096 owned frames with 256 context frames on
  each side; decoded windows stay at most 4,608 frames. Whole-source preparation
  therefore cannot delay every result until the end of a long video.
- `OPT010C370` adds explicit `AISS_CUT_WINDOW_FRAMES=8192` experimentation with
  at most 8,704 decoded frames. Missing/unsupported values retain 4,096. The
  setting is captured per request, never persisted as a user preference.
  Per-window cost events identify original frame ranges, wall/phase times and
  one RSS sample with the feature cache alive; this sample is not a peak.
  Promotion requires same-source iPad cut parity, time, peak RSS and thermal
  measurements; planning arithmetic alone cannot establish a speedup.
- `AISS_CUT_WINDOW_MODE=whole_cache` retains an explicit A/B baseline only up
  to the sealed cache-frame limit. Missing/unknown values and `bounded` use the
  incremental default; no flag can bypass the mandatory long-source bound.
  The app records requested/effective routing per run.
  Progress presentation uses engine-local frame counts and elapsed time;
  weighted coordinator fractions are not displayed as measured completion.
- Window origins remain multiples of 64 to preserve flow nomination cadence.
  Half-open frame ownership removes overlap duplicates without dropping adjacent
  exact cuts. Source FPS uses the shared rational frame clock; no media is
  re-encoded, persisted, resampled or substituted in the project.
  The source's first presentation timestamp anchors the window clock, and
  half-frame end clipping excludes the next range's sample on coarse-timescale
  NTSC media. The window plan is a lazy collection, independent of source length.
- `ContentViewModel+ManualMediaAnalysis.swift` owns current-request publication,
  progress and the existing progressive analysis Undo/cancel/save transaction.
  The immutable v1.3.4 runtime remains unchanged.
  Window results retain original-frame recovery seeds; large feature/diagnostic
  arrays are released before the next window, while accepted cut output remains.
- `VideoCutAnalysisExecutionPolicy.swift` owns live cut-worker priority and
  cancellation delivery. Each window resolves the governor's effective budget
  after its interaction/thermal checkpoint. Recovery hysteresis, memory, power
  and activity restrictions remain authoritative. An idle user request below
  `.critical` heat uses user-initiated priority (`THM018` ladder); restriction
  or recovery changes the next unit.
  The old coordinator cannot donate its captured priority to these workers.
  Window cost events record requested and actual priority. Workers remain
  sequential, and cancellation joins the active worker before returning.
  This changes scheduling, not the sealed detector, frame clock or persistence.
- `VideoCutAnalysisInspectionPolicy.swift` owns request-local VAD coverage.
  Display tiers -3/-2/-1 inspect completed VAD edges with 0.5/0.75/1-second
  margins, and tier 0 also inspects a one-second band around each speech
  midpoint. Positive tiers, absent/incomplete or invalid VAD retain full
  coverage. Every supplied edge is preserved even for overlapping ranges.
  The current media's completed waveform VAD is captured by the manual-analysis
  bridge before any worker starts; no VAD model or new persisted preference is
  introduced. Cut source FPS, frame indices and video duration remain unchanged.
  The window planner keeps disjoint inspected regions on the original 4096
  grid, with 64-aligned decoder origins and bounded context. It never joins
  nonadjacent media, so skipped spans cannot create synthetic cut seams.
  Progress counts inspected frames; source length, skipped frames and actual
  decoded frames including context are logged separately. Context may be read
  inside a skipped interval, but no boundary/diagnostic/recovery seed there is
  published. The app's extra verifier uses the same bounded regions instead of
  falling back to a whole-video scan. This trades interior cut recall for less
  work only at the user's requested lower precision levels.
- `SilenceCutFramePolicy.swift` owns VAD speech-complement ranges and normalizes
  the adjustable minimum silence (0.1–3.0 seconds, default 0.5) and speech guard
  (0.1–1.0 seconds, default 0.2) to 0.1-second steps before frame conversion.
  `ClipAnalysisSettingsStore.swift` owns the app preference, and the optional
  `TaptionProjectUserSettingsAsset` fields own project restore and queue snapshots.
  `WaveformVADRunPopupView.swift` previews slider movement, then commits each
  value on release through `ContentViewModel+Settings.swift`.
  `SilenceCutEditPlanner.swift` plans NLE split/ripple deletion without media
  I/O; `ContentViewModel+SilenceCutEditing.swift` publishes one Undo/save
  transaction after current media/VAD revision checks.
  Cut-candidate origin persists as analysis, manual, silence or backward-compatible
  legacy; subtitle auto-snap excludes silence origin.
- `ClipAnalysisSettingsStore` owns the seven display tiers (`CUT013P432`):
  -3...+3. An explicit selection maps to sealed engine levels -10, -5, -1,
  0, +5, +6, +10. Existing raw -10...+10 project/preferences remain stored
  unchanged; the UI maps them to the nearest displayed tier. Factory default is
  raw/display 0. This changes selection and inspection coverage, not sealed
  profiles or the project storage schema.
- `VideoClipAnalysisFeaturePlanPolicy` selects the sealed runtime's level-only
  feature cache for manual/explicit display tiers -3 and -2 as well as the
  existing concurrent Auto Caption route. The -1 tier remains on the all-level
  cache: a 63-cut control video lost an authored frame at 1260 with the
  level-only cache. Balance and positive tiers retain all-level diagnostics and
  conditional recovery. Source FPS, decoded-window ownership and sealed
  detector code remain unchanged.
- `VideoCutBoundaryVerificationPolicy.nearbySamples` owns the indexed lookup
  of an inclusive verification window in presentation-ordered samples. It
  preserves sparse/duplicate frame entries and verification values while
  avoiding a complete sample-array scan for every candidate. The verifier's
  acceptance rules, source FPS and cut-frame mapping remain unchanged.
  Report-only 320x180/256x144 engine experiments do not replace the sealed
  runtime; time improvements require independent cut-quality validation.
- `VideoCutMotionBoundaryReview` in `VideoCutBoundaryBackgroundDetector.swift`
  owns request-local app review of sealed `motion_jump` output. It reads five
  consecutive frames on the source's first-PTS clock, rejects same-scene motion,
  and keeps isolated small edits or incomplete evidence. Manual analysis uses
  the same decision for progressive publication, recovery and final commit in
  both whole-cache and windowed routes. Decisions are discarded with the request;
  no persisted setting, engine API or project format is added (`CUT010F378`).
- Windowed behavior requires real encoded seam/FPS/cancellation tests plus
  source-identity checks. Simulator and compact fixtures do not close the
  representative long-source iPad memory/thermal/background gate.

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
  neighbor move every `0.5 s`. `VideoTransportButton` owns only press/repeat and
  cancellation lifecycle. The manager publishes each preview immediately and
  routes one existing subtitle-move commit on release; no transport-hold state
  is persisted independently.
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

## Avatar speech animation boundary

Avatar speech animation is derived presentation data. It must never mutate
canonical audio, subtitle text, subtitle timing, speaker identity or VAD frame
truth.

- `SpeakerAvatarVoiceEnvelope` owns the immutable per-cue amplitude samples and
  source-frame VAD decisions.
- `SpeakerAvatarFrameResolver` owns the UI-free speech/silence gate, mouth
  intensity and deterministic tile selection. An authoritative silent VAD frame
  must resolve to one stable neutral tile with no transition.
- `ContentViewModel+SpeakerAvatarPerformance.swift` only composes waveform and
  authoritative VAD snapshots into cue metadata. VAD completion is routed once
  through `ContentViewModel+WaveformSpeechRegionResultApplication.swift`.
- `SubtitleMetadataSidecar` persists cue animation metadata, while
  `AISSProjectVADAssetStore` persists the detector result and detector key. A
  reopened project must therefore reproduce the same silence boundary and
  mouth response without reinterpreting the media.
- Projects without stored VAD decisions retain deterministic energy/subtitle
  fallback behavior; this compatibility path cannot be reported as an
  authoritative silence result.

## Captions used for video output

`BatchCaptionQueueRunCoordinator` owns one transient existing/new-caption choice
for a Start intent when subtitle or burned video is selected and the queue has
completed captions. SRT-only and cut-only runs keep their existing route. Reuse
does not reset completed items; missing captions follow normal processing. New
generation protects the current editor, asks the queue store for proof-checked
immutable edited inputs, and admits new revisions only after destination and
authorization preflight. `BatchCaptionQueueSubtitleRegeneration` preserves old
revision artifacts and validates the original item against the current queue.
The new revision is processed once before the selected outputs run serially.

`SubtitleVideoCaptionChoiceCoordinator` owns the standalone editor's pending
choice/task. `ContentView` supplies document identity and existing export actions;
`ContentViewModel+ExportCaptionRegeneration` awaits the existing canonical run
and rejects failed, cancelled or superseded recognition before export. Regeneration
enables captioning for this invocation and retains edited cuts. Both flows use
`SubtitleVideoCaptionChoiceMenu` and the shared popup card. No new project schema,
persistent setting, renderer, or speech engine is introduced.

## Auto Caption final boundary ownership

Auto Caption retains decoder words and VAD evidence through language packaging,
then publishes timing exactly once through the frame-native final boundary
owner. The selective route is `STT1 -> selective STT2 -> optional empty-gap
recovery (STT1 candidates -> STT2 confirmation) -> language packaging once ->
word/speech-edge refinement -> learned readability timing -> short-gap boundary
resolution -> exact-cut finalizer once -> publish`.

- Full Whisper comparison preserves the STT1 baseline and may instead run
  `STT1 -> empty-gap STT1 preparation -> release STT1 -> full STT2 comparison ->
  empty-gap STT2 confirmation -> release STT2`, followed by the same final
  packaging/publication sequence. The request-local `WhisperPreparedEmptyGapRecovery`
  carries values only, never a graph or persistent state. Reuse requires the
  same request, secondary model, source FPS, baseline rows and current empty
  windows; changed edits/selection or a selective fallback discard the plan and
  release the retained secondary graph before scanning again. The execution
  adapter also releases the retained graph on early exits and cancellation.
- `WhisperRecognitionEmptyGapRecovery.swift` owns the finite empty-gap pass:
  complement the completed cue coverage and protected edit ranges on the
  original frame grid, process at most 30 seconds per decoder input, release
  STT1 before STT2, and admit only independently confirmed additions. It does
  not use the old VAD silence decision to exclude a gap, re-run existing cues,
  replace their text, or recursively retry an empty result. Punctuation/spacing/
  case differences are ignored for confirmation; word disagreement or low
  confidence leaves the gap empty. This is conservative agreement evidence,
  not a claim of measured real-audio recognition accuracy.
- `ContentViewModel+WhisperEmptyGapRecovery.swift` supplies selected installed
  models, request/resource checkpoints, current protected ranges and measured
  window counts. It runs only behind an enabled, available STT2 lane; existing
  unsupported combinations, memory/thermal restrictions and cancellation remain
  enforced. Failures retain the prior completed packet. Raw STT1 remains the
  first-pass snapshot, raw STT2 includes the extra verification decoder rows,
  and `empty_gap_recovery_*` diagnostics distinguish the new pass. No new
  project schema or persistent toggle is introduced.

- `TaptionSubtitlePolicy/SubtitleFinalBoundaryPolicy.swift` owns the pure,
  runtime-independent model validation, deterministic 50:50 VAD-gap midpoint
  and exact-cut priority policy. `SubtitleTimingRefinementPipeline.swift` owns
  the immutable boundary-DL strategy request/result types and the app adapter.
  A usable, pair-matched DL frame wins; absence, cancellation, invalid output
  or an unverified model retains its explicit status and falls back to the
  deterministic integer-frame midpoint.
- `TaptionSubtitlePolicy/PolicyArtifacts/subtitle_boundary_mlp_v1.json` is the
  promoted first-party dense-network artifact. `SubtitleBoundaryMLPModel.swift`
  validates its schema, licenses, held-out metrics and exact layer shape before
  running the weights locally. `Scripts/train_subtitle_boundary_model.py` owns
  deterministic offline training from human-authored cue timing matched to the
  production VAD gap; training media and extracted examples are not app
  resources. When DL timing is enabled, the final owner runs this bundled model
  after STT2 assembly and before fallback or the exact-cut finalizer.
- A resolved short gap has one canonical shared boundary. A verified local
  boundary-model frame wins; otherwise both cue edges meet at the 50:50
  integer-frame midpoint of the authoritative VAD gap. Odd-frame gaps floor
  from the left and a one-frame minimum preserves the only valid meeting frame.
  Provenance states
  whether the source was model, `midpoint_50_50`, or exact cut. Legacy
  `vad_ratio_30_70` evidence remains decodable for project reopen.
- The exact-cut finalizer is the last timing mutation and has the highest
  priority. No DL, VAD, readability or gap pass may run after it.
  Its cut-only shared alignment uses a three-second per-edge limit, independent
  of the interactive magnet. Neighboring captions meet at the same exact cut;
  covered silence and short residual cut gaps are reconciled before publication.
  Protected user-edited caption/silence ranges are immutable barriers. Distinct
  exact-cut anchors remain fixed, and no real caption text or identity is merged
  or deleted by this finalizer (`CUT908E001`–`CUT908E003`).
- `WhisperRecognitionProgressiveSnapshotPacket` is the immutable runtime seam
  for externally prepared boundary decisions. A missing external decision does
  not claim neural success: the final owner attempts the verified bundled model
  and records `value`, `unavailable` or `invalid`; only a verified value may
  outrank the deterministic fallback. `ContentViewModel+WhisperProgressiveRecognition.swift`
  only supplies current cut evidence and publishes the completed result.
- `SpeechTimelineAnalysis` persists each adjacent-cue boundary decision beside
  final cue frames and normalized engine/model provenance. Older assets without
  the optional decision field remain readable.
- Language packaging may split or merge text but must not erase a real acoustic
  gap before the final boundary owner sees it. VAD and noise-reduced PCM remain
  analysis evidence; they do not mutate source audio or outrank a final cut.
- Speaker recognition remains attribution-only and cannot change subtitle text,
  timing, order or the final boundary decision.

## Existing code

Do not perform a wholesale legacy refactor merely to satisfy this contract.
Keep stable behavior intact. Apply the boundary when a new feature begins, and
extract an existing responsibility only when that feature or a reproduced bug
requires the same owner. Each extraction remains its own reviewed change.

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

## Editor theme boundary

- `TaptionThemeKit` owns the theme catalog, persisted RGB values, low-blue
  contract and numeric color math, including quantization, hue, chroma,
  luminance, compositing and contrast decisions.
- `TaptionThemeKit/TaptionDesignTokenCatalog.swift` and the bundled
  `taption-design-tokens.json` also own the non-color design system as three
  strict levels: private primitive values, typed semantic roles and concrete
  button/toggle/popup component tokens. Semantic tokens may reference only
  primitives; component tokens may reference only semantics.
- `TaptionThemeKit/TaptionSettingsComponentTokens.swift` packages the existing
  Settings slider, dropdown and primary-popup geometry without importing an
  Apple UI framework. App-side Settings components combine that geometry with
  typography/button tokens and colors from the active palette; feature views
  may keep only content-specific widths and interaction geometry.
- App adapters convert package RGB values into SwiftUI `Color` values and map
  semantic/component roles to screens. `TaptionControlMetrics.swift` and
  `TaptionButtonFamilyMetrics.swift` are compatibility bridges for existing
  call sites, not second numeric owners. New or modified shared UI consumes
  semantic or component tokens and never primitive values or repeated literals.
- The existing settings owner persists the selected built-in theme identifier
  and, only for the custom choice, one complete validated palette payload. The
  package remains UI-free and owns schema validation, resolution and palette
  identity; the settings popup owns an in-memory draft and commits once on
  Apply. Cancel never persists preview state, and Factory Reset removes the
  custom payload before restoring Obsidian Gold.
- Compact and regular responsive tokens may adapt non-editor layout gaps and
  card padding. Exact timeline, subtitle-frame, video-canvas and gesture hit
  geometry remains with its existing feature owner and cannot be changed by a
  visual-token update.
- The 36-entry built-in catalog remains append-only: `TaptionThemeKit` owns
  stable raw IDs, family/polarity metadata, complete role tables and palette
  signatures, while `EditorThemePaletteCatalog.swift` only adapts those
  definitions for app rendering. `EditorInterfaceUserThemeCatalog.swift`
  owns the bounded personal collection's UUID, normalized name, palette,
  timestamps, deterministic order, duplicate-name policy and validation.
- `EditorInterfaceUserSettingsStore.swift` owns the atomic personal-catalog
  file and one-time migration from the legacy single `custom_theme.json`.
  `EditorInterfaceSettings` embeds the complete resolved custom palette for
  portability and may carry the optional personal-theme UUID; a missing or
  corrupt personal entry must not erase that embedded snapshot or unrelated
  settings. Names never participate in palette/render-cache identity.
- `EditorSettingsPopupView+Release.swift` owns gallery selection, the draft
  custom-palette session, named-theme prompts and the explicit active-theme
  delete/replacement decision. Apply publishes one settings change only after
  catalog readback; Cancel restores the entry snapshot and never persists a
  preview draft. The personal collection is always rendered after bundled
  families and its final cell is the new-theme action.
- `EditorThemePreviewScene.swift` is a read-only preview environment. Draft
  colors may update its visible palette synchronously, but preview state must
  not reach global settings, the project, Undo or persistence. The scene's
  component/token reuse and bounded zoom/pan are presentation contracts; it
  must not become a second color or geometry system. Project-level resolved
  palette embedding remains with `TaptionProjectUserSettingsAsset` only after
  that owner receives an explicit portability allowlist.

## Consent-gated external problem-report boundary

- `TaptionExternalBugReportPackageBuilder` owns the bounded recent-window,
  all-channel redaction, gzip verification and temporary attachment lifecycle.
  It reads existing diagnostics but never weakens or rewrites internal device
  evidence logs, and fails closed on malformed or unsupported records.
- `EditorSettingsPopupView` owns only ephemeral unchecked consent state. Opening
  or cancelling the popup creates no package, consent is never persisted, and
  the Mail action cannot run until the checkbox is selected.
- `BugReportMailPresenter` owns `MFMailComposeViewController` presentation,
  Bcc addressing, attachment MIME/readback, result classification and cleanup.
  Apple Mail owns sender-account selection and the final Send/Cancel action;
  Taption does not claim delivery and cannot force an iCloud sender.
- The root `ContentView`/`EditorCanvasView` callbacks only request a freshly
  sanitized package after consent. Focused proof starts with external-package
  redaction/window/size tests and consent, Mail-unavailable, Bcc, MIME and
  cleanup presentation tests, followed by separate physical iPhone/iPad Mail
  composer evidence.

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
  `TaptionProjectFormatKit` owns the portable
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
  `isPanelVisible`, and a dismissed queue no longer owns the Auto Caption menu.
  Explicit import, successful group reopen or admitted execution redisplays it.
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
  not require an editor appearance to know the installed models.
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

## FINALiER project package (`PKG015F504`)

- Decision (owner, 2026-10-15): the native project truth is one versioned
  `.finalier` directory package. No `.fcpxml`/`.assets`/`.aissproj`/`.taptionarchive`
  compatibility or migration exists; those files are never opened as projects.
  This supersedes every "future `.taptionproj`" wording above and `RB-003`'s
  migration clause. Bundle ID, iCloud container (`iCloud.com.taption.studio`) and
  `Taption*` module/type names stay frozen. SRT, WebVTT and FCPXML are exports.
- Owners. Pure schema (Foundation/CryptoKit only, no `FileManager`):
  `TaptionProjectFormatKit` adds `TaptionFinalierPackageManifest`,
  `...Generation`, `...Document`, `...MediaRecord`, `...BlobRef`,
  `...PackageLayout` (names, relative-path safety, hashing). Package I/O:
  a second target `TaptionFinalierPackageIO` in the same Swift package owns
  staging, validation, publication, recovery and pruning behind an injectable
  `FinalierPackageFileSystem` protocol (fault injection); it is app-model-free.
  App seam: `Core/Common/Project/TaptionFinalierProjectStore.swift` maps
  `TaptionFinalierSaveSnapshot` (immutable, captured on the main actor, the
  successor of `TaptionFCPXMLProjectSaveSnapshot`) to DTOs, owns security scope,
  `NSFileCoordinator` and iCloud download state, and publishes the result.
  `LocalAISSProjectStore` keeps listing/rename/duplicate/delete/memo for packages;
  `RecentProjectStore` keeps recents. `ContentViewModel` keeps only
  `loadedAISSProjectURL` (now the package URL) and open/save bridges.
- Runtime. One actor per project identity serializes publication; autosave and
  explicit Save share it. Each publication is one immutable generation. Open
  admits only the current `ProjectOpenLoadSession` result. State derived from a
  generation (waveform, caches) is tagged with generation ID and discarded when
  a newer head is published by another writer.
- Layout (`<name>.finalier/`, `<name>` is display only; identity is `projectID`):
  `package.json` (write-once: `format`, `formatVersion`, `minReaderVersion`,
  `projectID`, `createdAt`); `Generations/<seq>-<uuid>/` (immutable);
  `Blobs/sha256/<aa>/<hash>` (write-once content-addressed); `Media/<mediaID>/`
  (managed originals); `Derived/` (regenerable, outside every hash);
  `.staging/` (in-flight; never read as truth); `Quarantine/` (rejected generations).
- A generation holds `generation.json` (`sequence`, `generationID`,
  `parentGenerationID`, `savedAt`, `appBuild`, per-file role/size/SHA-256, blob
  refs, root hash) plus `timeline.json` (rational FPS, `totalFrames`, clips with
  `sourceInstanceID`, cuts, transitions, markers, filler state, integer frames
  only), `subtitles.json` (stable IDs, frame ranges, text, speaker, per-cue
  avatar performance, style), `settings.json` (project user settings, VAD
  settings, edit environment, canvas, browser memo), `translations.json`,
  `media.json`. Frame records are canonical; no float seconds, no FCPXML or SRT
  parse on open (the former frame-sidecar fast path becomes the only path).
- Analysis assets are blobs referenced from `generation.json`: speech timeline
  analysis, recognition baseline, VAD (`waveform-vad.tpwvad`), speaker
  recognition and `Speakers` voice profiles, source subtitles and structure
  marker, audio-enhancement payloads and `AvatarCharacters` pack files. `Derived/`
  holds waveform peaks, NLE clip-edit cache, home poster and cut-analysis cache;
  each file keeps its own schema/hash/generation binding, is written with a
  per-file atomic replace, may be deleted at any time and never blocks open.
- Media records (`media.json`): `mediaID`, `kind` (`external`, `managed`,
  `photoLibrary`), file name, byte size, duration frames, rational FPS,
  dimensions, audio layout, content fingerprint (size plus head/tail SHA-256),
  optional Photos local identifier, and `bookmark` (security-scoped bookmark
  data; never a bare absolute path; the last path is a hint only). Bookmark data
  is device/app-bound: another device that cannot resolve it uses relink.
  Original media is never moved, rewritten or deleted by the package.
- Generation protocol. (1) Capture the immutable snapshot, then preflight free
  space (`volumeAvailableCapacityForImportantUsage` >= new bytes x 1.25 + 32 MB)
  and fail with a typed error before any write. (2) Write missing blobs through
  temp-plus-rename; idempotent. (3) Build the generation in
  `.staging/<uuid>/`, `synchronize()` each file, write `generation.json` last.
  (4) Re-read and validate every size/hash and the schema; cooperative
  cancellation is honored only before step 5. (5) `rename` the staging directory
  to `Generations/<seq>-<uuid>`; that single rename is the commit. (6) Prune:
  keep the head, its two ancestors and any conflict heads; blobs and
  `.staging` entries unreferenced and older than 24 h are removed last.
- Recovery on open and before every save: choose the highest `sequence` whose
  `generation.json` and files validate. A newer invalid or partial generation is
  moved to `Quarantine/` (not deleted) and reported once; the previous valid
  generation opens. Zero valid generations is the only unrecoverable state and
  names the quarantine path. Process kill, ENOSPC, `EIO` and cancellation
  therefore leave the previous complete generation readable; power-loss
  durability is best effort, not claimed. A dataless iCloud item is requested
  with `startDownloadingUbiquitousItem`; "not yet downloaded" is a retriable
  `unavailable` state, never "corrupt".
- iCloud conflicts: generation files are write-once, so file-level conflict
  versions cannot arise. Two devices saving from one parent create sibling heads
  (`parentGenerationID` equal, different `generationID`). The newer `savedAt`
  becomes head, the sibling is retained as a conflict head, and the user is told
  once with "Open Other Version as Copy", which materializes an independent
  package (new `projectID`). No head is pruned or merged silently.
- Relink: a replacement file is accepted only when duration frames and rational
  FPS match the record (dimensions/audio layout/fingerprint mismatch warns); the
  result is one new generation touching only `media.json`, never timeline
  frames. Consolidate Media streams a cancellable, space-preflighted copy of each
  `external`/`photoLibrary` source into `Media/<mediaID>/` (temp name, size+hash
  verified), then one generation flips `kind` to
  `managed` and keeps the old bookmark as `origin`. Originals are untouched.
- Export derivatives. `SRTExport.contents`, `WebVTTFormatter.format` and
  `FinalCutProjectExport.makeXML` read the in-memory/published document at the
  chosen generation and write only to a user destination or `Derived/exports/`,
  with a header naming `projectID` and `generationID`. Nothing reads a derivative
  back as project truth. Native FCPXML open is removed; third-party Final Cut and
  LumaFusion files remain import-to-new-project only (owner confirmation open).
- Type plan. One owner `TaptionFinalierDocumentType` declares
  `UTType(exportedAs: "com.taption.studio.finalier-project", conformingTo:
  .package)`. `Info.plist` gains one `UTExportedTypeDeclarations` entry
  (conforms to `com.apple.package`, `public.composite-content`; extension
  `finalier`) and one `CFBundleDocumentTypes` entry (Editor, `LSHandlerRank`
  Owner); `.fcpxml`/`.aissproj` have no plist declarations today and get none.
  `openFileTypes`/`projectFileTypes` add the type and drop the `.taptionarchive`
  and native `fcpxml` types; `.onOpenURL` gains a `.finalier` route to the same
  guarded open. Identifier uniqueness, Files single-item display, AirDrop,
  iCloud Drive upload and Open-In are physical-device gates.
- Consumers. Queue checkpoints use `project.finalier`; `BatchCaptionQueueProjectProofs`
  prove `generation.json` root hash plus package layout instead of
  `project.fcpxml` and `project.assets/manifest.json`, and checkpoint copies are
  single-generation snapshots written by the package I/O target, not directory
  copies. `TaptionCollectionManifest` moves to schema 2 with `.finalier`
  `projectRelativePath` values (schema 1 rejected). Avatar import stages pack
  files as blobs and the same generation commit publishes them (the
  `suspendAvatar`/journal dance disappears). Recents use one `finalierProject`
  kind keyed by `projectID`; persisted `aissProject`/`fcpxmlProject` rows are
  dropped without affecting valid rows.
- Legacy open entry points removed (verified paths): `ContentViewModel+AISSProjectOpen.swift`
  (`loadAISSProject`, `reportAISSProjectLoadFailure`); `AISSProjectReader`,
  `AISSProjectEditableTrackLoader`, `AISSProjectFinalTrackSaver` and
  `ContentViewModel.projectEditableTrackLoader`; `PairedFileResolver.isAISSProjectFile`,
  `isFCPXMLFile` and `ImportedFileBatch.projectURLs/fcpxmlURLs`; the legacy branch
  of `openRecentProject` and `prefetchProjectBrowserEntryForOpen`;
  `RecentProjectSourceKind.aissProject/.fcpxmlProject`; native branches of
  `ContentViewModel+FCPXMLProjectOpen.swift`, `openRecentFCPXMLProject`,
  `ProjectFolderImportResolver.isNativeTaptionProject`; in `LocalAISSProjectStore`
  `save`, `importTaptionProject`, `importTaptionProjectArchive`, `makeExportSnapshot`;
  `TaptionFCPXMLProjectWriter`, `...SaveJournal` and `...AssetsReader`;
  `saveCurrentLocalProjectSnapshot` and the `AISS_FORCE_RECENT_PROJECT_PATH`
  fixtures. Proof is `b0-impact-map.md`; Info.plist needs no removal.
- B2c (2026-10-17). Queue/collection checkpoint copies are written by
  `FinalierPackage.writeGenerationSnapshot(to:generationID:)`
  (`TaptionFinalierPackageIO/FinalierPackage+Snapshot.swift`): `package.json`
  with the same `projectID`, exactly the generation the proofs name (or the head),
  its files byte for byte, only its blobs and managed media; never other
  generations, `Quarantine/` or `.staging/`. `BatchCaptionQueueProjectProofs
  .writeSnapshot/provenGenerationID` is the only app caller
  (`BatchCaptionCollectionStore.copyNativeProject`, `BatchCaptionQueueStore
  .editableProjectURL`). Relink / Consolidate Media: `Core/Common/Project/
  FinalierProjectStore+Media.swift` owns acceptance (`FinalierMediaProbe`
  frames + rational FPS; dimensions/fingerprint only warn), the one-generation
  `media.json`-only publish and the managed copy with `origin` bookmark;
  `ContentViewModel+FinalierMediaRelink.swift` owns the published
  `finalierMediaRelinkRequest` (set on the main actor inside
  `presentFinalierOpenNotices` before the open returns) and the AVFoundation
  probe; `UI/Release/Features/FinalierMedia/FinalierMediaRelinkView.swift` renders
  it (mount point in `ContentView.swift` is pending; copy in
  `Language/screens/pkg_b.json`). After a relink/consolidate the loaded project is
  reopened from the new generation. Legacy `AISSProjectReader`/`...EditableTrackLoader`
  now live only as test fixtures (`TaptionTests/Core/Project/AISSProjectFixture*.swift`);
  `AISSProjectFinalTrackSaver` is deleted; `AISSProjectCutBoundary(Kind)` and
  `AISSProjectReferenceTrackSnapshot` stay in `AISSProjectFieldMapping.swift`.
- Proof gates: package tests with a fault-injecting file system (kill at every
  step, ENOSPC, EIO, cancel, partial iCloud arrival, sibling heads, newer
  schema), the app-level suites named in the impact map, and physical
  Files/iCloud/external-media/UTType checks; none substitutes for another.

## iPhone portrait editor state boundary (`IPHN019A1`)

- Two session-only states exist and nothing else is new:
  `UX/Release/PhoneEditorToolsExpansionStore.swift` (collapsed/expanded transport
  pill; the key column no longer depends on it) and
  `UX/Release/PhoneSubtitleRowsStore.swift` (extra subtitle rows, 0...6, set by
  the preview-height handle). Neither is persisted, neither is read by an iPad
  or landscape layout, and neither belongs in `ContentViewModel`.
- Geometry is pure and testable: the frame math lives in
  `EditorWidgetLayoutBuilder.makePhonePortraitLayout(for:extraSubtitleRows:topBleed:)`
  and `PhoneTransportPillPlacement`; views only read measured frames. The
  preview takes exactly the status-bar bleed so every widget below keeps its
  screen position, and the pill is anchored from the measured touch-widget
  height plus the bar top and the window's home-indicator inset.
- Document data, edit meaning, undo and save semantics are untouched; the new
  tab icons call the existing save, export, undo and redo actions.
- Proof: the layout and pill suites in CODEMAP, then physical iPhone
  observation (not yet done for stage 4).
