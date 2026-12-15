# Speech, analysis and Auto Caption boundaries

VAD, STT, learning, translation tracks, audio enhancement, cut analysis, shared speech runtimes and Auto Caption ownership. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

## Standalone VAD runtime boundary (`PL8R4M2Q7V`)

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

## AI Settings boundary (`AI8S4M2Q7V`, local translation actions)

`AI8S4M2Q7V` exposes provider truth plus approved local translation model
install/delete actions while unsupported remote execution stays fail-closed:

- `ios/Taption/Core/Release/AI/AIProviderCapabilityRegistry.swift` is UI-free.
  It declares provider-neutral capabilities and truthful availability for Apple
  Foundation Models, a downloaded local LLM, Claude, ChatGPT/OpenAI, Gemini,
  Muse, Pickle and later approved providers, plus each provider's connection
  admission (Claude user key enabled, the other external providers listed but
  disabled) and the one `AIProviderID` to `SubtitleTranslationProviderID`
  mapping; it does not execute a provider, download a model, hold credentials
  or send network requests.
- `ios/Taption/UI/Release/Features/AISettings/AISettingsState.swift` and
  `AISettingsCoordinator.swift` own immutable provider rows, the five
  `AISettingsTab` sub-tabs (`apiKeys`, `agentConnection`, `apiConnection`,
  `subtitleLearning`, `correctionNotes`; `AITAB1213`) and ephemeral
  presentation state. `SettingsCloudKeySectionPlacement` (`AIKEYC1214`) places
  cloud STT key cards on one surface (in `API Keys` when the AI tab is open,
  and in `Settings > System` while the AI tab is closed in Release), rendered
  by `AISettingsSpeechAPIStatusSectionView.swift`.
  `AISettingsModelPresentation.swift` and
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
  subtitle request/result adapter. AI Settings introduces no secret
  store (the External AI credential store below is the only one) and no
  AI-owned `ContentViewModel` state machine.

This boundary composes the existing translation-track and subtitle-proofreading
owners. Local Qwen inference and explicit user-driven stable-ID JSON exchange
are admitted; credentials, embedded web sessions, automatic remote requests and
media transfer remain prohibited inside this boundary. A user-owned provider
key and its requests belong to the External AI owners below, never to AI
Settings; AI Settings only hosts their section.

## External AI connection boundary (`FEAT-028`, Phases 1–4)

Owner decision 2026-11-29: the app-owned relay (`FEAT-031`, "AI assist policy
boundary") is the default path; the user-key owners below are its later second
transport and share its transport protocol.

Owners, rules and the decision record are in
[`EXTERNAL_AI_CONNECTION_DESIGN.md`](../../product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md)
"Architecture"; the gate is `EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`. Phase 1
(`BYOA1130P1`) owns the connection. Phase 2 (`BYOA1204P2`) polishes subtitle text.

- `Core/Release/ExternalAI/ExternalAITransport.swift`: the shared
  `ExternalAITransport` protocol (relay and user key are two implementations),
  the typed `ExternalAITransportFailure` set, the injectable
  `ExternalAIHTTPClient` seam and the ephemeral `URLSession` client (no cache,
  cookies or credential storage).
- `Core/Release/ExternalAI/ExternalAIClaudeTransport.swift`: the Claude user-key
  transport and the only app file the policy audit lets name a provider host.
  Its connection check is one `GET /v1/models/{model}` (no tokens generated).
- `Core/Release/ExternalAI/ExternalAICredentialStore.swift`: one synchronizable
  Keychain generic-password item per provider, accessible when unlocked.
- `Core/Release/ExternalAI/ExternalAIConsentStore.swift`: per-project opt-in in
  app preferences keyed by project ID, off by default, never in the package.
- `UI/Release/Features/ExternalAI/`: `ExternalAIConnectionCoordinator` (key
  draft, save/replace/delete, user-started check, project opt-in; the key is
  kept only as the draft) and `ExternalAIConnectionSectionView`, shown in the
  AI settings AI Agent Connection tab (and key-only in API Keys, `AITAB1213`).
  The AI tab stays closed in Release; a DEBUG-only
  `-FinalierExternalAIConnectionPreview` argument reopens it for simulator
  checks. `ContentView` passes `model.loadedAISSProjectURL` to
  `EditorCanvasView.externalAIProjectURL`.
- Phase 2 core: `ExternalAIPolishTask` (snapshot, chunk planner, validator),
  `ExternalAIPolishCoordinator` (consent, stale and run states; never edits) and
  `ExternalAIClaudeTransport+Polish` (request and answer).
- Phase 2 UI: `ExternalAIPolishSession` connects the open document and applies
  accepted changes through `SubtitleBulkTextEditBridge` (one Undo);
  `ExternalAIPolishSectionView` shows the summary, progress and checklist.
  Proof: `ExternalAIPolishTests`.
- Phase 3 engine (ADR `BYOA1213P3`): `ExternalAIProposalEngine.swift` holds the
  `ExternalAIProposalTask` protocol (pure task values) and the one generic
  `ExternalAIProposalCoordinator` (consent, per-send confirmation, stale,
  cancel, accept once). Every task uses it; since `BYOA1213P6` polish and
  translation review are `ExternalAIPolishTask`/`ExternalAITranslationReviewTask`
  behind thin coordinators that keep the Phase 2 state shape (translation
  review passes `isCurrent` for its track check).
- Speaker check: `ExternalAISpeakerReviewTask` (opaque `A`/`B` labels, chunks,
  validator), `ExternalAIClaudeTransport+SpeakerReview`, and
  `ExternalAISpeakerReviewSession`/`SectionView`. Accepted changes apply through
  `SubtitleBulkSpeakerEditBridge` → `applySubtitleBulkSpeakerEdits` (one Undo;
  text and timing unchanged; mixed-speaker rows are never sent or changed).
  Proof: `ExternalAISpeakerReviewTests`.
- Glossary proposals: `ExternalAIGlossaryTask` (text-only chunks, validator:
  one word each side, new to the note, really occurs as a whole word),
  `ExternalAIClaudeTransport+Glossary`, and `ExternalAIGlossarySession`/
  `SectionView`. Accepted terms go to the correction note through
  `WordCorrectionNoteEditorViewModel.addReviewedGlossary(data:)`, the same
  admission as a glossary file (`WordCorrectionGlossary`); subtitles are not
  edited. Proof: `ExternalAIGlossaryTests`.
- Sound descriptions: `Core/Release/SoundEvents/SoundEventDetection.swift`
  (on-device `SNClassifySoundRequest` over every audio track of the playing
  asset, windows merged by `SoundEventMerger`; no audio leaves the device),
  `ExternalAISoundDescriptionTask` (event → overlapping or nearest row, one
  per row, bracketed rows skipped; cue validator),
  `ExternalAIClaudeTransport+SoundDescription` (sends sound kind and row text
  only), `ExternalAISoundDescriptionSession`/`SectionView`. The audio comes
  through `SoundEventAudioSourceBridge` (ContentView environment); accepted
  cues apply through the bulk text edit (`externalAISoundDescription`, one
  Undo, timing unchanged). Proof: `ExternalAISoundDescriptionTests`.
- Publishing text (Phase 4): `ExternalAIPublishingTask` (whole transcript in
  one sampled request; chapters only at row starts, first at 0, 10 s apart),
  `ExternalAIClaudeTransport+Publishing` (sends row text and whole-second
  starts only), `ExternalAIPublishingSession`/`SectionView`. Chapters apply
  through `ProposedChapterMarkerBridge` (ContentView environment) to
  `ContentViewModel.applyProposedChapterMarkers` in
  `ContentViewModel+ProposedChapters.swift` (timeline marker owner, one Undo,
  subtitles unchanged); title, description and thumbnail copy go to the
  clipboard. Proof: `ExternalAIPublishingTests`.
- Shorts spans (Phase 4): `ExternalAIShortsTask` (row runs of 8–60 s, no
  overlap, at most three), `ExternalAIClaudeTransport+Shorts` (row text with
  start/end in tenths of a second), `ExternalAIShortsSession`/`SectionView`.
  Spans apply as memo markers through the same bridge to
  `applyProposedMemoMarkers` (one Undo; a marker that already has a memo is
  kept). Proof: `ExternalAIShortsTests`.
- Transcript Q&A (Phase 4): `ExternalAITranscriptQuestionTask` (question plus
  rows in chunks, matches bounded and deduplicated),
  `ExternalAIClaudeTransport+TranscriptQuestion` (question, row text and
  whole-second starts only), `ExternalAITranscriptQuestionSession`/`SectionView`.
  Results only navigate through the same bridge's `jumpToSubtitle`
  (`selectSubtitleAndSyncPlayback`); no document change, no Undo entry.
  Proof: `ExternalAITranscriptQuestionTests`.
- Focused proof: `ios/TaptionTests/Core/ExternalAI/ExternalAIConnectionTests.swift`
  and `ios/Scripts/test_audit_external_ai_subtitle_review_policy.py`.

- Credential, transport, envelope, chunk planning, validation, consent and the
  run state machine are separate UI-free owners; none is `ContentViewModel`
  state. Only the transport owner may name a provider host.
- `AIProviderID` is the one provider identity. `SubtitleTranslationProviderID`
  is persisted provenance only and maps from it in one place.
- A run reads an immutable subtitle snapshot with its source revision and
  returns a proposal. The subtitle owner applies an accepted proposal as one
  undo step; a stale revision cannot be applied.
- Consent is device state keyed by project ID and is not part of the
  `.finalier` package. The key lives only in the Keychain.

## AI assist policy boundary (`AIASST1128`, `FEAT-031`)

Design: `ios/Reports/AIASST1128/result.md`. Only the UI-free policy slice exists.

- `Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/` owns
  frame-native filler/silence/sparse-speech candidates and the cut plan
  (`SpeechCleanupCandidateDetector`), the client credit guard
  (`AIAssistCallGate`, `AIAssistResponseCache`, `AIAssistFailurePolicy`) and
  the context-correction contract, prefilter, validator and candidate merge
  (`ContextCorrectionProposal.swift`). It imports no UI, network, media or project
  owner and never edits subtitles or the timeline.
- Filler/silence cleanup (on-device, in source): state machine, selection
  (row toggle, select-all, 30% strip scrub; review-only sparse marks never
  join a cut), stale-revision rejection and popup state are owned by
  `UI/Release/Features/AIAssist/SpeechCleanupCoordinator.swift` with
  `SpeechCleanupState.swift`, `SpeechCleanupView.swift` (overlay, card, strip)
  and `SpeechCleanupStrings.swift` (copy in `Language/screens/speech_cleanup.json`).
  `ContentViewModel` holds only `let speechCleanup`; the bridge
  `ContentViewModel+SpeechCleanup.swift` builds the stored-frame snapshot
  (requires completed VAD; refuses hidden clips and transitions) and applies a
  plan through `SilenceCutEditPlanner` and `registerNLETimelineEdit` as one
  undo step. Entry: project menu and the iPhone More menu. No persistence.
  Timeline stripes (`STRIPE1201`, owner choice 2026-12-01): closing a fresh,
  unapplied list keeps its selected cut ranges as
  `SpeechCleanupCoordinator.timelineMarks`; `SpeechCleanupTimelineStripesView`
  draws them in the waveform panel's foreground slot only while the timeline
  revision and length are unchanged. Reopening the popup clears them.
- Pencil zigzag capture (`ZIGZAG1130`, `ZIGZAG1215`, on-device, behind a
  device setting, default off): `UI/Release/Features/AIAssist/PencilZigzagSettingStore.swift`
  owns the per-device `UserDefaults` opt-in flag (default `false`, never in
  `.finalier`). `UI/Release/Features/AIAssist/PencilZigzagCaptureView.swift`
  accepts Apple Pencil touches only (finger touches pass through), feeds
  coalesced non-predicted samples to `PencilStrokeClassificationPolicy.classify`
  on lift, and maps `.zigzag` ranges through `scrubFrameRange` into
  `SpeechCleanupCoordinator.scrub` without adding state to `ContentViewModel`.
- Planned app owners (none in source yet): relay transport, device
  attestation, consent and result stores under `Core/Release/AIAssist/`,
  presentation under `UI/Release/Features/AIAssist/`, and a narrow
  `ContentViewModel+AIAssist.swift` bridge. Owner decision 2026-11-29 made the
  app-owned relay the default path (`EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`);
  the relay transport is the only app file that may name the relay host, and
  the audit is widened for it in the batch that adds it.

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
- `UI/Release/Features/SubtitleLearning/` owns Settings presentation and the app
  coordinator. `Core/Common/SubtitleLearning/` retains only app-model adapters,
  guidance and lint/runtime composition. `ContentViewModel` may provide an
  immutable current-project snapshot and apply a reviewed proposal only; it
  does not duplicate the package dataset, job, policy or artifact state.
- The package imports `TaptionSubtitlePolicy` for the existing deterministic
  policy values and imports no SwiftUI, UIKit, AVFoundation, Photos, iCloud,
  provider secret or app model. It rejects incompatible or unsigned release
  artifacts and leaves the active artifact unchanged after a failed job.
  Legacy learning files are never decoded into this schema.
- Edit pairs (`PERS1201A01`, dataset schema v2): `SubtitleLearningEditPair`
  and `SubtitleLearningDatasetManifestV2` add the edit history of a pair
  (pair and hashed project identity, engine, confidence, word times, edit and
  undo counts, review state) to the v1 fields, and `SubtitleLearningNoiseFilter`
  owns the hard exclusions: a reverted edit, no edit, a rewrite, a mixed
  session, low Whisper confidence, another script, a repeated pair, and a
  digits-or-symbols-only change seen once. An excluded pair is kept with its
  reason and never enters a training split; validation runs the filter again
  on what was stored. The trainer's `noise_filter.py` applies the same rules
  and two shared fixtures pin the verdicts and the digest. The manual Export
  Dataset button still writes schema v1. Nothing collects pairs
  automatically, and no pair leaves the device: both stay the owner's word.
- Personalization key vault (`PERS1201A01` section 6):
  `Core/Release/Security/` owns the key hierarchy and file encryption of
  personalization data. `PersonalizationKeyVault` wraps a random master key
  once under a key derived from the 6-digit PIN (PBKDF2-HMAC-SHA256, 600,000
  iterations, recorded in the vault record so the KDF can change) and once
  under a 32-byte recovery key (`PersonalizationRecoveryKey`, shown once as
  Crockford Base32). A PIN change re-wraps the master key only. Wrong PINs
  are counted in the record: from the fifth each costs a growing delay, the
  tenth locks the PIN and only the recovery key opens the vault.
  `PersonalizationEnvelopeCrypto` encrypts each file with AES-256-GCM, a
  fresh nonce and the file's user, kind and id as authenticated data.
  `PersonalizationKeyVaultStore` is the one file that holds the record; the
  PIN, the master key and the recovery key are stored nowhere and logged
  nowhere. System APIs only (CryptoKit, CommonCrypto, Security). No screen
  and no caller exists yet: the feature stays off.
- Delegation envelope (`PERS1201A01` section 6.3):
  `PersonalizationDelegationSeal` builds the format for one remote training
  job: the job's data under a one-time job key (AES-256-GCM), the job key
  sealed to the worker's public key (HPKE with X25519, HKDF-SHA256 and
  ChaCha20-Poly1305, CryptoKit), and a one-time reply key the worker seals
  the adapter back to. The master key, PIN and recovery key are not part of
  it. It sends nothing; the worker public key is a parameter, to be pinned in
  the bundle when a worker exists, and no key is in the repository. Sending
  an envelope needs the owner's word and the relay of the later stage.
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

## Continued analysis task outcome boundary

- `Core/Common/Utilities/ContinuedAnalysisTaskCoordinator.swift` owns
  task-identifier-scoped terminal outcomes for late operating-system callbacks.
  Known success publishes completed progress, known failure reports failure,
  and unknown completion does not claim 100% progress. Stale callbacks cannot
  attach to or expire another analysis session.
- Focused proof: `ContinuedAnalysisTaskCoordinatorTests`, including
  `lateTaskCompletionUsesKnownTerminalOutcome()` and
  `staleSystemTaskCannotAttachToOrExpireAnotherAnalysisSession()`.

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
- Translation review apply (`FEAT-028` Phase 3, `BYOA1204P3`):
  `replaceReviewedSubtitleTranslationTrack` replaces the reviewed track and
  registers the changed translated texts as one entry of the shared edit
  history (`SubtitleTranslationTextEdit` in `SubtitleEditHistory.swift`:
  track ID plus before/after text of the changed cues only).
  `restoreSubtitleTranslationTexts` is the only Undo/Redo writer. It is all or
  nothing, and leaves a removed, regenerated or since-changed track as it is.
  It never changes source subtitles, cue IDs, timing, the source revision or
  a track's stale state. Other translation-state changes (enable, target,
  provider, generated tracks) are still outside the history.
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

## Speech recognition engine selection boundary (owner 2026-11-30 20:02)

- Settings → Speech owns exactly three choices: 자동, Whisper, Deepgram.
  `EditorInterfaceSettings.SpeechRecognitionEngine` is the persisted value
  (device-scoped, default `auto`). AssemblyAI is not an option and must not be
  added: the owner excluded it on 2026-11-30.
- `Core/Release/Speech/STTEngine/STTEngineRoutingPolicy.swift` is the UI-free
  route rule: `auto` runs Whisper first and continues with Deepgram only after
  a failure; a pinned engine stays pinned; a pinned engine that cannot run (no
  relay in this build) announces that and runs the on-device engine instead.
- `ContentViewModel+STTEngineRouting.swift` is the only start path for both the
  manual start and the combined 자동 자막 stage. It returns a task covering the
  primary engine and its automatic fallback, so the combined stage's canonical
  terminal wait ends on the engine that actually publishes.
- A failure announces the fallback before it starts (`STTEngineNotice`); it is
  never a silent engine switch. The declined send confirmation ends the run.
- `ContentViewModel+DeepgramRecognition.swift` mirrors the Apple
  SpeechTranscriber route: same extractor, same caption mapper, same
  publication and editable track. Only the middle differs (relay upload).
- Extracted audio leaves the device only after the per-send summary
  confirmation required by [`EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`](../../product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md);
  no automatic upload exists.
- Offline behaviour is unchanged: Whisper stays the on-device engine and the
  only route that works with no network or relay.
- `STTENG1212`: the Settings row appears only when the build sets
  `FINALIER_AI_RELAY_BASE_URL` (`STTEngineRelayConfiguration.showsEngineChoice`);
  until the relay ships no build does, so every run is on-device. The relay
  side is `tools/finalier-ai-relay/src/speech-to-text.js`
  (`POST /v1/stt/transcribe`, audio/wav body, App Attest assertion over
  body | challenge, Pro entitlement, 6 a day, 1 a minute, shared month cap).

## Audio enhancement boundary (`NF8R4M2Q7V`, `NR8R4M2Q7V`, `DFNOUT0903`, `VAD908D001`)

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
- `AudioEnhancementPCMFile.swift` and `AudioEnhancementALACDerivativeStore.swift`
  keep decode, processing and validated ALAC publication disk-backed with
  bounded buffers, full settings/source provenance, cancellation and progress.
  `AudioEnhancementALACDerivativeStore.swift` owns original-file checksum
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
  mono WebRTC APM adapter per channel. No unavailable engine may silently fall
  back to another one. Project restore admits only the current exact metadata
  and otherwise fails closed without migration.
- `UI/Release/Features/AudioEnhancement/` owns independent engine draft controls,
  persisted preferences and presentation state. Both switches default Off;
  the stored raw noise-reduction and speech-enhancement levels each range
  1...10, default 5, and existing raw settings are unchanged on read/reopen.
  The controls present WebRTC noise reduction as five measured strength steps
  plus `0` for off and Clear Voice as four steps with its own switch;
  `AudioEnhancementEngineID.noiseReductionSteps` maps a step to its
  representative raw level.
  `WaveformVADRunPopupView.swift` hosts them inside VAD; the existing VAD-only
  analysis compatibility toggle remains separate. When both engines are On,
  WebRTC APM precedes Taption Clear Voice on the same PCM source; disabled
  stages are skipped. The runtime preserves legacy single-engine settings and
  records the complete ordered settings in one final ALAC derivative.
  `ContentViewModel+AudioEnhancement.swift` is a composition bridge to player,
  waveform, VAD, Auto Caption, speaker and export owners; it extracts Photos
  audio without changing the original and preserves valid original-selected
  derivatives across bypass/reopen. It is not the filter state machine, job,
  cache or persistence owner. `ContentViewModel+AutoCaptionMenuRun.swift` and
  standalone VAD start processing only after Start All or Start VAD and await
  the matching filtered audio before analysis.
- The existing `WebRTCAPMNoiseSuppressor.swift` remains both the admitted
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
  whole-artifact hash step before decoding, run off the main actor
  (`verifiedWhisperMenuModelInstallInfo` is `nonisolated`).
- Pinned model artifacts (`sha256-directory-v1`, `SpeechRuntimeModelCatalog`).
  Medium and Small carry a checksum and byte count; a pinned model whose
  directory digest or size differs is not restored, and a download that does not
  match fails with `artifactIntegrityMismatch`. Small also pins `revision`
  (`0f63a78…`): `SpeechRuntimeDecoder.downloadModel(revision:)` resolves the
  variant folder and snapshots it at that commit instead of following `main`.
  The digest is identical across every upstream revision checked, so changing the
  revision needs a new digest proof, not just a new hash. A pinned model needs
  the free-space preflight (size plus 256 MB headroom). Large deletion matches
  exact variant, raw ID or display name only (a bare `large` token would also
  delete the Turbo folder). The download path and `verifiedWhisperMenuModelInstallInfo` apply the same
  manifest rule as restore (`whisperMenuModelMatchesPinnedManifest`).
- `VoiceInputWebRTCVADStream.consume(samples:)` walks whole frames by index and
  checks cancellation every 256 frames; a cancelled call drops the rest of its
  input and leaves at most one partial frame pending, so a later call can
  complete it. Do not reintroduce a per-frame `removeFirst` (quadratic).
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
- `Packages/TaptionSpeechServerCore/` is not a runtime consumer of this package
  and cannot claim Studio decoder parity. Any headless connection depends on
  this package and uses the same request/result and provenance contracts
  rather than copying or simplifying the decoder.
- Moving an owner into the package means moving one authoritative owner at a
  time and retaining only temporary source-compatible app aliases or value
  adapters; the old competing implementation must be absent, focused
  package/app tests must pass and the serialized app build must succeed.

## Headless Studio speech runtime boundary (`STU31RTM08`)

- `Packages/TaptionSpeechServerCore/` owns only UI-free request/result DTOs,
  provenance, canonical integer-frame cue conversion, cancellation and the
  ordered `VAD -> Whisper -> packaging/refinement` route. It must not own a
  second decoder, timing policy, model catalog or media renderer.
- The concrete adapter composes `TaptionSpeechRuntimeKit` with the host media
  adapter and the shared subtitle refinement policy, extracted from the
  existing Studio owners `Core/Release/Media/AudioSpeechRegionExtractor.swift`,
  `Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift`,
  `Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift` and
  `Core/Release/Speech/SubtitleTimingRefinementPipeline.swift`. Without that
  dependency and a real fixture, `TaptionSpeechServerCore` is a contract
  package only and a copied or simplified server implementation cannot claim
  Studio parity. `ContentViewModel+*Recognition.swift` remains the iOS
  composition bridge and is not imported by the package. WhisperKit, VAD,
  packaging, refinement, model and provenance versions are one shared route.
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
  exact frame/time semantics. Extraction requires consumer evidence,
  dependency-graph reconciliation and parity tests before source moves.

## Sealed Cut Analysis runtime boundary (`RF4L8P2K7M`, `CUT015E`)

- `ios/Packages/TaptionCutAnalysisKit/` owns the review source, level
  profiles, detector, native CLI and public API; its source declares v1.4.0
  (`TaptionCutAnalysisKitVersion.current`): no unread verification lattice, no
  positional cadence nominations, a 0.60 edge prefilter for `-10...-2` and
  bit-identical flow post-processing optimizations.
  `CutAnalysisEngineOptions.legacyV134` reproduces v1.3.4 for benchmarks.
- `ios/Packages/TaptionCutAnalysisRuntime/` routes the app through the sealed
  v1.4.0 binary (tag `cut-analysis-v1.4.0`, sealed by
  `ios/Scripts/build_taption_cut_analysis_runtime_xcframework.sh
  --candidate-version 1.4.0`; `Candidates/<version>` keeps each provenance
  copy). Source-file membership, aggregate source hash and annotated tag are
  the sealed identity; moving declarations between files changes that identity
  even when executable behavior is intended to remain equal, so a source
  refactor ships only as a separately versioned candidate with a new tag and
  the full accuracy, timing, API/ABI and binary-consumer seal.
- `ios/Scripts/evaluate_cut_analysis_level_ladder.py --reference-results` owns
  the level-ladder gate (work-monotonic counters across every level, median
  wall time across the product steps, equal-work pairs not timed) with its
  negative control; fixture/scoring scripts own evidence generation.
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
- `ContentViewModel+ManualMediaAnalysis.swift` owns app composition,
  current-request publication, the level-qualified plan per step, short-source
  runtime routing and progress; `ContentViewModel+NLEProgressiveClipAnalysis.swift`
  owns the one analysis Undo/cancel transaction and preserves foreground
  subtitle edits by suppressing stale auto-snap/rollback; bounded media-open
  prescan remains in `ContentViewModel+MediaCutBoundaryPrescan.swift`. The
  sealed runtime itself remains unchanged.
  `VideoClipAnalysisTimelineProjection` (`Core/Common/Project`) owns placing a
  run's frames on the timeline as the user left it (`CUTGAP1112`): it anchors
  each analysis frame to its source footage when the batch opens, is the
  identity while clips were only split, and replaces the total-frame equality
  guard, so a trim, delete or reorder made during the run no longer marks the
  run stale. The batch owner holds the one projection for the open batch.
  When precise recovery supersedes provisional cuts on a timeline the user
  edited during the run, the batch owner heals only those cuts in place; the
  baseline rebuild remains for a timeline that was only split. Cut candidates
  are recorded on the drawn timeline (`drawnCutCandidateFrame`), and a cut
  inside a clip the user hid is not applied.
  A timeline edit registered while the batch is open splits it: the analysis
  cuts so far are committed as the undo step before the user's edit and the
  batch continues from the edited timeline, so undo walks analysis, edit,
  analysis in order. Cancelling a batch that was split this way also heals
  the earlier analysis cuts, as one more undo step, and keeps the user's edit.
  Window results retain original-frame recovery seeds; large feature/diagnostic
  arrays are released before the next window, while accepted cut output remains.
- `VideoCutAnalysisExecutionPolicy.swift` owns live cut-worker priority,
  cancellation delivery and the 2,048-frame pressured-unit bound with
  unchanged governor hysteresis. Each window resolves the governor's effective budget
  after its interaction/thermal checkpoint. Recovery hysteresis, memory, power
  and activity restrictions remain authoritative. An idle user request below
  `.critical` heat uses user-initiated priority (`THM018` ladder); restriction
  or recovery changes the next unit.
  The old coordinator cannot donate its captured priority to these workers.
  Window cost events record requested and actual priority. Workers remain
  sequential, and cancellation joins the active worker before returning.
  This changes scheduling, not the sealed detector, frame clock or persistence.
- `VideoCutAnalysisInspectionPolicy.swift` owns request-local VAD coverage.
  Display steps `-1` and `0` inspect completed VAD edges with a one-second
  margin, and step `0` also inspects a one-second band around each speech
  midpoint. Positive steps, absent/incomplete or invalid VAD retain full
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
- `ClipAnalysisSettingsStore` owns the six-step product ladder
  (`selectablePrecisionSteps` `-1...+4`, mapped to sealed engine levels
  `-8, -3, +5, +6, +8, +9`). Existing raw `-10...+10` project/preference
  values remain stored unchanged; `displayStep(forRawPrecision:)` maps them to
  the product step with the same measured recall and
  `productPrecisionStep(forRawPrecision:)` is the level actually analysed.
  Factory default is display 0. This changes selection and inspection
  coverage, not sealed profiles or the project storage schema.
- `VideoClipAnalysisFeaturePlanPolicy` selects the sealed runtime's
  level-qualified feature cache for every product step except the most
  sensitive one, and for the concurrent Auto Caption route; the top step keeps
  the all-level cache because its recovery diagnostics need it. Source FPS,
  decoded-window ownership and sealed detector code remain unchanged.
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
- Unified Auto Caption model list and Cohere gate (`STTUNI1213`, `COH8GB1213`):
  `Core/Release/Speech/SpeechRecognitionModelList.swift` owns the single
  on-device (Apple Speech, Whisper, Cohere Transcribe 2.0 Nano/2.0) and cloud
  (Deepgram, ElevenLabs Scribe, Cartesia Ink) selection list where tap order
  assigns STT1 then STT2 (Cohere and cloud engines are STT1-only).
  `UI/Release/Features/CohereRecognition/CohereTranscribeDownloadCenter.swift`
  owns Cohere model downloads, and
  `Core/Release/Speech/Cohere/CohereTranscribeEngineCatalog.swift` enforces the
  8 GB nominal (7 GiB physical) RAM gate for Cohere 2.0 (Nano has no RAM gate).
- Opt-in cloud recognition (`FNR1207A01`, `ELB1209A01`, beta):
  `Core/Release/Speech/CloudSTTProvider.swift` selects between Cartesia Ink
  (`CartesiaInkRecognitionRuntime.swift`) and ElevenLabs Scribe `scribe_v3`
  (`ElevenLabsScribeRecognitionRuntime.swift`). Each runtime owns its request,
  response parsing, word-to-chunk mapping, WAV repackaging of extracted audio,
  failure causes and fallback decision; `CartesiaInkRoutePolicy.swift` owns the
  user's device-local Keychain keys, engine choice, per-project consent and
  route decision. `UI/Release/Features/CloudRecognition/CartesiaInkRunGate.swift`
  owns run-time state: the single confirmed (armed) run, bound to one
  combined-run generation, and the view-model entry
  `startCombinedAutoCaptionRunThroughCloudGate`. A cloud run rides the chunk
  path of `ContentViewModel+AppleSpeechTranscriberRecognition.swift` (one
  request, one task); on failure that run ends as failed and the same combined
  run is started again on the device. Queue runs and every other caller are
  never armed. `ContentViewModel` holds only the gate and the prompt value.
