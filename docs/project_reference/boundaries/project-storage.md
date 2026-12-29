# Project, storage and file boundaries

FINALiER package (`finalier-kit`), project settings, Files-visible storage, storage breakdown, temp/cache routing, offline review package, queue traces and problem reports. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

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

## Settings storage breakdown (`STRGBD1206`)

- `Core/Common/Diagnostics/AppStorageBreakdown.swift` owns a read-only scan of
  the app bundle, Documents, Library and tmp. Each file belongs to its most
  specific line, so the lines add up to the app's allocated size. It has no
  delete path and no cache policy.
- `UI/Release/Features/StorageBreakdown/StorageBreakdownCoordinator.swift` owns
  the measured value and builds the folder list from the owners' own path
  functions (Whisper menu models current and legacy, `AIModelInstaller`,
  `SpeakerDiarizationEngineModelInstaller`, the private Hub root, the E5RT
  cache). A new downloadable model family must be added there.
  `StorageBreakdownCard.swift` renders it in Settings > System. No state lives
  in `ContentViewModel`.
- Proof: `AppStorageBreakdownTests`. Agreement with the iPadOS storage figure
  is a physical gate.

## Transcript, QC report and WebVTT import

- `Core/Common/Transcript/TranscriptFormatter.swift` owns display-only TXT /
  Markdown transcript text (gap and blank cues skipped, per-line speaker runs,
  optional timecodes, same-speaker merging). `QCReportFormatter.swift` owns the
  read-only QC CSV / text rows built from the existing per-cue lint findings
  with the SRT export's cue numbers, end normalisation and timestamp codec.
  Both consume the FPS-corrected snapshot and never write project state.
- `UI/Release/Features/Export/TextReportExportDocument.swift` owns UTF-8 delivery and the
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
- Canonical `.finalier` packages, source media and user exports are outside
  every reset/eviction root. Focused proof starts with storage-scope,
  generation-race, gzip integrity/cancellation/concurrency, inventory and
  aggregate-LRU tests, followed by existing owner cache/autosave suites.

## Project format package boundary (`PL8R4M2Q7V`)

- The package is **not owned by this repository**. It lives at
  `~/Documents/finalier-kit` (product `FinalierProjectFormatKit`, tag `01.04.00`)
  because BOKKI Editor consumes the same code. `ios/Packages/FinalierProjectFormatKit`
  is a git-tracked **symlink** to `../../../finalier-kit`, so Xcode keeps one
  local package reference, the dependency catalog keeps one source of truth, and
  the app never carries a second copy of the format. Editing the format means
  editing that repository and cutting a tag — not editing a file under `ios/`.
- `ios/Packages/FinalierProjectFormatKit/` owns only Foundation/CryptoKit-based persisted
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
  second project model or change `.finalier` package authority.
- Focused proof is the kit's own `FinalierProjectFormatKitTests`
  (including the `FinalierFormatContractTests` drift canaries, the
  `FinalierTimelineMappingTests` mapping/geometry cases and the
  `FinalierSettingsContractTests` key contract) plus the existing
  `FinalierProjectStoreTests` and `LocalAISSProjectStoreRenameDuplicateTests`.
  Xcode linkage, dependency-catalog reconciliation and an app compile prove the
  adapter boundary separately from package round-trip behavior.
- Format seams and who pins each one:

  | Seam | Contract | Pinned by |
  |---|---|---|
  | S1 | generation format tag `finalier.generation/1` | kit (`FinalierFormatContractTests`) |
  | S2 | root-hash blob line | kit |
  | S3 | `settings.json` key set | kit owns the 11 keys (`FinalierSettingsKeys`, `FinalierSettingsContract`); each app owns the values and still pins its own `CodingKeys` and real published bytes (`FinalierSettingsSeamTests`) |
  | S4 | translations payload hash | kit (matches BOKKI's hardcoded `aec980e0…4170`) |
  | S5 | canonical file set | kit |

- The kit also owns the **deleted-clip display mapping**
  (`FinalierTimelineMapping`, `FinalierTimelineGeometry`, since `01.03.00`): kept
  ranges, compressed display duration, whole↔display projection and the
  x↔seconds geometry. It is not a format seam — none of it is persisted — but it
  is the one place the two apps must agree, because a hidden clip changes what a
  pixel means. FINALiER reaches it through `NLETimelineDisplay`
  (`editor-timeline.md` "Hidden-clip stored and drawn timeline boundary"); BOKKI
  calls it directly and keeps the old names as typealiases in `TimelineInteraction.swift`
  because `App/` is not a SwiftPM target and a rename there would compile
  unchecked.

- **Reference form is B1 today, B2 later.** B1 (current) is the workspace-internal
  symlink: the sibling repository must sit next to this one. B2 is a remote
  package reference with a version pin, which removes the symlink and the
  side-by-side checkout requirement. The migration is a pbxproj-only change —
  replace the `XCLocalSwiftPackageReference` for `Packages/FinalierProjectFormatKit`
  with an `XCRemoteSwiftPackageReference` at the kit's remote URL pinned to a
  `01.03.00`-style tag, delete the symlink, then re-run
  `build_dependency_version_catalog.py write`. No Swift source changes, because
  the product names are already the shipping names.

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

## Consent-gated external problem-report boundary

- `TaptionExternalBugReportPackageBuilder` owns the bounded recent-window,
  all-channel redaction, gzip verification and temporary attachment lifecycle.
  It reads existing diagnostics but never weakens or rewrites internal device
  evidence logs, and fails closed on malformed or unsupported records.
- `EditorSettingsPopupView` owns only ephemeral unchecked consent state. Opening
  or cancelling the popup creates no report, consent is never persisted, and
  neither Send nor Share File can run until the checkbox is selected. The iCloud
  log upload button is hidden (`BGXPOS1126`); its callback stays wired.
- `BugReportPostHogSender` owns delivery (`BGXPOS1126`): one
  `bug_report_submitted` event to the PostHog project's public capture endpoint,
  a fresh random distinct ID per report, no person profile, report text bounded
  to the header plus the newest lines. The returned report ID is shown to the
  user for deletion requests. The email (MessageUI) route was removed.
  The project key is read from the build (`POSTHOG_API_KEY` in Info.plist, set
  by the git-ignored `ios/Config/PostHog.local.xcconfig`); a build without it
  refuses to send (`PHG1208A01`).
- `FinalierAnalytics` (`Core/Common/Diagnostics/`) owns anonymous usage events
  (`PHG1208A01`): the five event names, the closed screen list, the property
  allowlist, the buckets and the per-install random ID. It never imports the
  SDK. `FinalierAnalyticsSDK` (app target only, excluded from the test host)
  owns SDK start-up and copies `FinalierAnalytics.SDKSettings` onto it: no
  session replay, no automatic screen, lifecycle or interaction capture, no
  person profiles, no swizzling. A new event property is added to the allowlist
  there and nowhere else; user text, file names, paths and project names never
  qualify.
- `BugReportSupportSnapshot` owns the count-and-hash project facts, model versions and
  device resource state the report adds (`SUPDGN1104`). The review button shows the
  builder's exact text from memory and writes no file. The share-sheet route hands
  over the gzip package; `DiagnosticsLogSharePresentationModifier` removes that
  file when the sheet closes. Reports sent with Send are retained by PostHog under
  the project's retention; deletion is by report ID on request.
- The root `ContentView`/`EditorCanvasView` callbacks only build a freshly
  sanitized report after consent. Focused proof: external-package
  redaction/window/size tests, consent, the PostHog request-shape, rejection and
  bounding tests in `BugReportShareTests`, followed by a physical send whose event
  is read back in PostHog.

## Offline review package boundary (`REVPKG1104`, FEAT-017)

- The package is one self-contained HTML file (`<project>-review.html`) that a
  reviewer opens in any browser without FINALiER or a network: the cue list
  (cue number, start/end timecode and frame numbers derived from frames at the
  project FPS, findings from the editor's live `subtitleLintFindings`), a
  comment box per cue, a general comment, and a Save button that downloads one
  comments file (`<project>-review.comments.json`). `ReviewPackageBuilder`
  (`Core/Common/Review/`) is UI-free. Every project string enters the page
  through a JSON data block whose `<`, `>`, `&`, U+2028 and U+2029 are escaped
  and through `textContent`, never `innerHTML`; the title is HTML-escaped. The
  page carries `Content-Security-Policy: default-src 'none'` with a SHA-256
  hash for its own script and style, no remote URL, and `media-src` only when
  media is included. The page is localized in the app's language (en, ko
  authored) through `Language/screens/review_pkg.json`.
- Contents are opt-in and off by default: caption text and speaker names, and
  media files. The popup states what the package will contain before export.
  Without captions the page carries no caption text, speaker name, finding
  detail word or transcript content; only cue numbers, frames, timecodes and
  finding titles. The caption hash the reviewer's comment carries is
  `SHA-256(projectID | segmentID | text)`, salted per segment.
- Media, when chosen, is the timeline's referenced (not deleted) media files
  copied from their resolved URLs into `media/` beside `index.html` and zipped
  through `NSFileCoordinator` `.forUploading` (`<project>-review.zip`). No
  proxy is rendered; the owner explicitly chose to hand over the originals.
  Source media is never read for an HTML-only package.
- Export saves the project first through the existing save action (the same
  seam as the Media Manager; a project opened from outside the library moves
  into the library and the popup follows the new URL), then builds from the
  in-memory FPS-corrected subtitles (`correctedSubtitlesForCurrentFPS()`), so
  the package equals the saved document and no unsaved edit is lost. The Help
  practice session (`isHelpPracticeSession`) and a session without a saved
  package get the empty state and cannot export. The file is written under a
  temporary folder, shared through `DiagnosticsLogShareSheet`, and removed
  when the sheet closes.
- Reimport through the Files picker is untrusted: `ReviewCommentCodec` reads at
  most 2 MB, requires `schema == "finalier.review.comments"`, refuses a newer
  `version`, refuses a `project_id` other than the open project's, and
  validates every record (UUIDs, frame range, 64-hex hash, text length,
  comment count); bad records are rejected and counted, never repaired. Each
  accepted comment is reconciled against the live segments: same id with the
  same hash and frames is current, same id with another hash or frames is
  `changed`, an unknown id is `vanished`; an unanchored comment is `general`.
  Reimport never touches subtitle text, timing, frames, speakers or undo; the
  user reads the comments and acts in the editor.
- Imported comments persist in app storage, not in the package:
  `ReviewComments/<projectID>.json` under the user root
  (`format`, `schemaVersion`, `generation`, `imports`), written atomically
  through `SubtitleStylePresetStore.resolvedURL`. A newer schema blocks saving. An
  unreadable file is moved to a `.unreadable-*.json` sidecar before the first
  write. Statuses are recomputed from the live document at every presentation.
- Identity: `SubtitleSegment.id` is persisted as `subtitles.json` record `id`
  and restored verbatim by the fast open path (`ReviewPackageIdentityTests`).
  A legacy FCPXML project without a valid sidecar re-keys rows by order on
  open, so its comments surface as conflicts rather than silently rebinding.
- Out of scope: a rendered proxy, comment reply or resolve state, cloud
  accounts, and applying a comment to a caption automatically.

## FINALiER project package (`PKG015F504`)

- The native project truth is one versioned `.finalier` directory package. No
  `.fcpxml`/`.assets`/`.aissproj`/`.taptionarchive` compatibility or migration
  exists; those files are never opened as projects. Bundle ID, iCloud container
  (`iCloud.com.taption.studio`) and `Taption*` module/type names stay frozen.
  SRT, WebVTT and FCPXML are exports.
- Owners. Pure schema (Foundation/CryptoKit only, no `FileManager`):
  `FinalierProjectFormatKit` adds `TaptionFinalierPackageManifest`,
  `...Generation`, `...Document`, `...MediaRecord`, `...BlobRef`,
  `...PackageLayout` (names, relative-path safety, hashing). Package I/O:
  a second target `FinalierPackageIO` in the same Swift package owns
  staging, validation, publication, recovery and pruning behind an injectable
  `FinalierPackageFileSystem` protocol (fault injection); it is app-model-free.
  App seam: `Core/Common/Project/FinalierProjectStore.swift` maps
  `TaptionFinalierSaveSnapshot` (immutable, captured on the main actor, the
  successor of `TaptionFCPXMLProjectSaveSnapshot`) to DTOs, owns security scope,
  `NSFileCoordinator` and iCloud download state, and publishes the result.
  `LocalAISSProjectStore` keeps listing/rename/duplicate/delete/memo for packages;
  `RecentProjectStore` keeps recents. `ContentViewModel` keeps only
  `loadedAISSProjectURL` (the package URL) and open/save bridges.
  `Core/Common/Files/FinalierApplicationSupport.swift` reads the existing
  directory names in Application Support once. Both stores reuse a single
  `Finalier` or `FINALiER` directory and choose `Finalier` on a fresh install.
  If both exist, working sets stay in `Finalier` and user settings, presets,
  fonts, reviews, avatars and voice profiles stay in `FINALiER`. No files move.
  `Core/Common/Project/FinalierProjectPaths.swift` is the only project-path
  deriver (package URL to app-private working set and Caches derived
  directory); `FinalierProjectDocuments.swift` maps app DTOs onto package
  slots; `FinalierProjectMedia.swift` owns the media catalog and
  security-scoped bookmarks. `ContentViewModel+FCPXMLSave.swift` captures the
  immutable `TaptionFinalierSaveSnapshot`; `ContentViewModel+FCPXMLProjectOpen.swift`,
  `+TimelineFrameSidecars.swift` and `+RecentProjectOpen.swift` are the open
  bridges.
- Runtime. One actor per project identity serializes publication; autosave and
  explicit Save share it. Each publication is one immutable generation. Open
  admits only the current `ProjectOpenLoadSession` result. State derived from a
  generation (waveform, caches) is tagged with generation ID and discarded when
  a newer head is published by another writer.
- Ordering and main-actor rules (`REVPERF117`). A main-actor save publishes
  through `FinalierProjectStore.publishInCaptureOrder`, which enters the
  package's serial queue before the caller suspends, so overlapping saves of
  one package (autosave still in flight when Save, Home or a project switch
  saves) commit in capture order; the project lock alone is not FIFO. Files /
  Open In, folder import, conflict-copy open and the project browser open the
  package through `ContentViewModel.loadFinalierProjectOffMain`: read,
  validate and decode run off the main actor, only the prepared plan is applied
  and only if no newer open replaced it (`FinalierBackgroundOpenOutcome`);
  security scopes are released in its `finished` callback. A mixed selection
  (packages plus media or text) keeps the synchronous open so later entries
  still replace earlier ones in selection order. Open and delete remove the
  `.new-`/`.old-`/`.adopt-` working-set copies a killed rebuild left
  (`FinalierProjectPaths.removeWorkingSetDebris`).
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
- `timeline.json` schema is `finalier.timeline.v2`; `readableSchemas` is
  `{v1, v2}`. v2 adds one optional clip key, `is_deleted`. A v1 file has no such
  key and decodes as "nothing was deleted", so the bump is a read/write pair, not
  a replacement. Both apps write `true` for a hidden clip and read it back as a
  restorable clip (`FEAT-027`). A clip keeps its stored frames; only drawing,
  playback and user exports use the drawn timeline. An SRT saved or exported by the
  user is drawn, so hidden rows and hidden length are absent; the direct overwrite
  of an imported SRT runs only with no video loaded. The crash-recovery backup and
  the package keep stored rows.
  Proof: `FinalierDeletedClipModelTests` covers six layers
  separately because each fails silently on its own — the wire key, a record
  without the key, a deleted clip round trip, the mapped clip, a clip saved
  before the flag existed, the record builder — plus one real publish→open.
  `FinalierSettingsSeamTests` pins the two schema literals and the readable set.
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
- Relink: `Core/Common/Project/FinalierProjectStore+Media.swift` owns
  acceptance (`FinalierMediaProbe` duration frames and rational FPS must match
  the record; dimensions/audio layout/fingerprint mismatch only warns) and the
  one-generation `media.json`-only publish; timeline frames never change.
  A record with a picture size refuses a file with no video track
  (`FinalierMediaProbe.noVideoTrack`, `MEDFIX1128`). A `managed` record stays
  managed: relink runs only when its copy is missing and copies the replacement
  into `Media/<mediaID>/` with the replacement's bookmark as `origin`; an intact
  copy refuses the relink (owner decision 2026-11-29).
  Consolidate Media streams a cancellable, space-preflighted copy of each
  `external`/`photoLibrary` source into `Media/<mediaID>/` (temp name, size+hash
  verified), then one generation flips `kind` to `managed` and keeps the old
  bookmark as `origin`. Originals are untouched.
  `UI/Release/ContentViewModel+FinalierMediaRelink.swift` owns the published
  `finalierMediaRelinkRequest` (set on the main actor inside
  `presentFinalierOpenNotices` before the open returns) and the AVFoundation
  probe; `UI/Release/Features/FinalierMedia/FinalierMediaRelinkView.swift`
  renders it from `ContentView.swift` (copy in `Language/screens/pkg_b.json`).
  After a relink or consolidate the loaded project is reopened from the new
  generation.
- Media Manager (`MEDMGR1104`): the Project menu row posts
  `.taptionPresentFinalierMediaManager`; `ContentView` mounts
  `FinalierMediaManagerOverlayView`, which observes
  `UI/Release/Features/FinalierMedia/FinalierMediaManagerCoordinator.swift`
  directly (no new `EditorCanvasView` stored property). The coordinator owns the
  popup state, the compare-then-confirm relink (`FinalierMediaRelinkComparison`
  in `Core/Common/Project/FinalierMediaInventory.swift`: duration/FPS mismatch is
  still rejected by `validateReplacement`; file name, geometry, fingerprint or an
  unreadable probe need explicit confirmation), the cancellable copy
  (`consolidateMedia`, detached-task handle cancelled from the popup; a
  cancelled copy publishes nothing) and confirmed reference removal
  (`FinalierProjectStore.removeUnreferencedMediaRecords`: external records no
  clip references, deleted-but-kept clips count as references; the source file
  is never touched; a managed record is refused because no package API removes
  its bytes). `ContentViewModel+FinalierMediaManager.swift` only supplies the
  probe, the reopen hook and the log. Cache size reuses
  `temporaryWorkspaceUsage` / `clearTemporaryWorkspace`; no second cache owner.
- Avatar Packs (`AVTPCK1104`, FEAT-022 items 1 to 3). Three owners, none in
  `ContentViewModel`:
  - `Core/Common/Utilities/SpeakerAvatarSheetNormalizer.swift` turns an
    arbitrary square image into the strict 1,800 sheet: bounded read (64 MB, 8,192
    px declared side, orientation applied, downsampled through ImageIO instead of
    a full decode), logical 5-by-5 split of the oriented source, non-destructive
    `SpeakerAvatarSheetAdjustment` (scale, X/Y in logical cell pixels, reset) and
    per-tile replacement rendered per clipped cell, then per-tile diagnostics
    (populated, touches the cell edge, outside the radius-174 circle, subject
    bounds) plus a sheet-level transparent-background check. Output always goes
    through `SpeakerAvatarPackValidator`; the strict 1,800 path and the
    content-fingerprint identity are untouched.
  - `Core/Common/Utilities/SpeakerAvatarPackLibrary.swift` owns the
    `.taptionavatar` file (fixed-role container: magic, header JSON with the pack
    manifest and SHA-256 of each sheet, Talking PNG, Expression PNG; no entry
    names, so nothing can name a path) and the library operations rename
    (manifest display name only; the character and version never change),
    duplicate (new `avatar-pack-` character, same content fingerprint version),
    delete (pack directory plus the user Talking/Expression PNGs of a synced
    image-sheet pack, so the sync cannot resurrect it), export and strict import
    (bounded lengths, hash match, manifest schema 1, fixed sheet file names,
    sheets re-validated, tile lists and fingerprint version recomputed; a
    different source identifier prefix keeps the image-sheet sync from removing
    an imported pack). A project keeps its embedded copy under `AvatarCharacters`
    and `SpeakerAvatarProjectAssetStore.restore` reinstalls it, so deleting a
    library pack never changes a project.
  - `UI/Release/Features/AvatarPack/` (state, coordinator, view, strings) is the
    popup. `ContentView` mounts `AvatarPackManagerOverlayView`, which observes the
    coordinator (no new `EditorCanvasView` stored property); the Project menu and
    phone More menu rows post `.taptionPresentAvatarPackManager`.
    `ContentViewModel+AvatarPackManager.swift` only supplies the open project's
    imported characters, the log and the automation sheet seam
    (`TAPTION_AVATAR_IMPORT_SHEET_PATH`, UI tests only). Image work runs in
    detached tasks; the popup state is published on the main actor before and
    after every step.
  - Working-set transaction: `SpeakerAvatarProjectAssetStore.commit` is a
    journaled directory transaction inside the project's working directory
    (`.AvatarCharacters.commit-<id>.json` written after the generation commit,
    previous directory parked as `.AvatarCharacters.old-<id>`, staged directory
    moved in, previous removed, journal removed). `recoverInterruptedCommits`
    runs before every stage and every restore: a journal completes the swap, a
    parked previous without a live directory is restored, and orphan staging
    directories not held by this process are removed. The package generation
    stays the only truth; the working copy only converges to it. No `.finalier`
    format change was needed.
- Export derivatives. `SRTExport.contents`, `WebVTTFormatter.format` and
  `FinalCutProjectExport.makeXML` read the in-memory/published document at the
  chosen generation and write only to a user destination or `Derived/exports/`,
  with a header naming `projectID` and `generationID`. Nothing reads a derivative
  back as project truth. Native FCPXML open is removed; third-party Final Cut and
  LumaFusion files remain import-to-new-project only (owner confirmation open).
- Document type. `TaptionFinalierDocumentType` declares
  `UTType(exportedAs: "com.taption.studio.finalier-project", conformingTo:
  .package)`; `Info.plist` carries its `UTExportedTypeDeclarations` entry
  (extension `finalier`) and `CFBundleDocumentTypes` entry (Editor, Owner rank);
  `.fcpxml`/`.aissproj` have no plist declarations. `openFileTypes`/
  `projectFileTypes` and `.onOpenURL` route `.finalier` to the same guarded
  open. Identifier uniqueness, Files single-item display, AirDrop, iCloud Drive
  upload and Open-In are physical-device gates.
- Consumers. Queue checkpoints use `project.finalier`; `BatchCaptionQueueProjectProofs`
  proves the `generation.json` root hash plus package layout. Checkpoint copies
  are single-generation snapshots written by
  `FinalierPackage.writeGenerationSnapshot(to:generationID:)`
  (`FinalierPackageIO/FinalierPackage+Snapshot.swift`), never directory
  copies: `package.json` with the same `projectID`, exactly the generation the
  proofs name (or the head), its files byte for byte, only its blobs and managed
  media; never other generations, `Quarantine/` or `.staging/`.
  `BatchCaptionQueueProjectProofs.writeSnapshot/provenGenerationID` is the only
  app caller (`BatchCaptionCollectionStore.copyNativeProject`,
  `BatchCaptionQueueStore.editableProjectURL`). `TaptionCollectionManifest`
  (`schemaVersion = 1`; any other `schema` value is rejected on decode) stores
  child `projectRelativePath` values that name `.finalier` packages. Avatar import
  stages pack files as blobs and the same generation commit publishes them.
  Recents use one `finalierProject` kind keyed by `projectID`.
- Legacy readers exist only as test fixtures
  (`TaptionTests/Core/Project/AISSProjectFixture*.swift`); there is no
  app-side legacy project reader or saver. `AISSProjectCutBoundary(Kind)` and
  `AISSProjectReferenceTrackSnapshot` remain in
  `Core/Common/Project/AISSProjectFieldMapping.swift`.
- Proof gates: package tests with a fault-injecting file system (kill at every
  step, ENOSPC, EIO, cancel, partial iCloud arrival, sibling heads, newer
  schema), the app-level suites named in the impact map, and physical
  Files/iCloud/external-media/UTType checks; none substitutes for another.
