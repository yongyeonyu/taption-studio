# Taption Voice Transformation

> VoxWeave clean-room analysis and implementation specification
> Document status: development-ready proposal; no runtime, model, or dependency is approved by this document
> Taption feature name: **Voice Transformation** / **음성 변환**
> Research date: 2026-08-13 (Asia/Seoul)
> Upstream repository: `CheshireMew/VoxWeave`
> Audited upstream revision: `66292912ef11ce66b5941878ea4b988ca1028820`
> Upstream revision date: 2026-08-12T16:04:57+08:00

## 1. Executive decision

VoxWeave contains several product and engineering patterns that are valuable to
Taption: immutable conversion requests, model and source hashing, synchronized
A/B previews, selected-speaker conversion, deterministic long-audio chunking,
atomic artifact publication, durable cancellation/retry semantics, output
manifests, and explicit model provenance. Those patterns should be implemented
independently in Taption's native Swift architecture.

VoxWeave source code itself **must not be copied, linked, translated, bundled,
or used as a runtime dependency**. The audited repository is
`AGPL-3.0-only`, while Taption's shipping policy excludes GPL and AGPL code from
the paid closed-source App Store product. The reference RVC repository is MIT at
the revision pinned by VoxWeave, but that fact does not approve the RVC runtime,
its transitive dependencies, its model weights, or its use on iOS. Every engine,
runtime, model, index, and weight remains blocked until its own license,
distribution rights, output rights, security, App Store suitability, and
physical-device performance are verified.

The first deliverable is therefore a provider-neutral, local-first Voice
Transformation feature. It transforms an existing managed Voice Clip into a
new alternative Voice Clip without changing subtitle text, subtitle timing,
speaker-recognition profiles, or source media. A fake engine must prove the full
data and lifecycle architecture before a real inference engine is admitted.

### 1.1 Non-negotiable product contract

1. Source media and the source Voice Clip are never overwritten.
2. Subtitle IDs, text, speaker IDs, and exact frame boundaries are unchanged.
3. A transformation output has the same frame duration and canonical sample
   count as its input.
4. A generated output is not installed into the project until full decode,
   duration, sample, hash, and manifest validation pass.
5. A job uses one immutable snapshot of source, model, engine, parameters, and
   selected speakers. Changed inputs make the job fail closed.
6. Cancellation produces no visible project mutation and no partial final
   artifact.
7. One project mutation and one undo record occur only when the user installs a
   validated result.
8. All inference remains local unless a later, separately approved remote
   provider is explicitly selected by the user.
9. `SpeakerVoiceProfile` remains a first-party speaker-recognition centroid. It
   is not a voice-cloning model and must not be reused as one.
10. No AGPL/GPL source, Python runtime, PyTorch pickle, Qt, FastAPI, VoxWeave
    service, or GPL-enabled FFmpeg build enters Taption.

## 2. Research baseline and coverage

The analysis used a read-only clone of the upstream repository at the pinned
SHA above. The snapshot contains 157 tracked files and 99 Python test
functions. The following source groups were inspected rather than relying on
the screenshot or README alone.

| Upstream source group | What was inspected | Taption use |
|---|---|---|
| `README*.md`, `CHANGELOG.md` | Workflows, supported media, preview, real-time, batch, validation claims | Product inventory only |
| `LICENSE`, `THIRD_PARTY_NOTICES.md`, `MODEL_POLICY.md` | Source license, runtime/model boundaries, weight provenance | Mandatory legal firewall |
| `docs/ARCHITECTURE.md` | Process boundaries, job ownership, media pipeline, recovery | Independently designed ownership rules |
| `docs/PROTOCOL.md`, `protocol.py` | Commands, long jobs, request identity, events, error results | Typed internal Swift intents; no HTTP service |
| `schemas/*.json` | Model metadata, catalog metadata, conversion result manifest | Taption-native Codable schemas |
| `model_*`, `runtime_*`, `rvc_*` | Model inspection, install, engine adapter, worker lifetime | Capability-driven engine abstraction |
| `media_*`, `conversion_runner.py`, `artifacts.py`, `staging.py` | Decode, segmentation, alignment, quality checks, publication | Native AVFoundation pipeline |
| `realtime*.py` | VAD/gate, buffer lifetime, test mode, resource conflict | Later physical-device research only |
| `task_*`, `batch*`, `database.py` | Queue, state, retry, cancellation, recovery, dedupe | Feature-owned Swift job coordinator |
| `storage.py`, `diagnostics.py`, `logging_setup.py` | Archive verification, diagnostics, log redaction | Project asset and diagnostic policy |
| `tests/` | State, snapshot, publication, chunks, models, real-time, storage, protocol | Taption test matrix seed |

Upstream validation claims are contextual evidence only. They do not prove an
iOS engine, Taption integration, App Store compliance, or physical-device
behavior. Taption must produce its own simulator and connected-device evidence.

## 3. License, provenance, and clean-room firewall

### 3.1 Audited upstream boundary

| Item | Upstream state | Taption decision |
|---|---|---|
| VoxWeave application source | `AGPL-3.0-only` | Prohibited: do not copy, translate, link, bundle, or derive code |
| RVC reference core | MIT at upstream-pinned commit `4338f12c3c28c80b3ac015e2d0df66c41592746d` | Not approved; evaluate as a separate candidate only |
| PySide6 / Qt | LGPL/GPL alternatives | Not used; Taption UI remains native SwiftUI/UIKit |
| FFmpeg | Build-dependent; VoxWeave development build reports GPL enabled | Not used; media path remains AVFoundation-owned |
| Python / PyTorch stack | Desktop runtime and unsafe/general model formats | Not bundled; no Python or pickle loader in Taption |
| Silero VAD | MIT in upstream notice | Not imported; Taption retains its existing VAD ownership |
| WeSpeaker code/weights | Apache-2.0 code, CC-BY-4.0 named weights in upstream notice | Not imported; current Taption speaker path remains first-party |
| Optional separation model | Upstream catalog marks a weight license unknown | Prohibited until exact commercial redistribution rights exist |
| User-provided RVC `.pth` / `.index` | Rights vary per model and subject | Shipping import disabled until safe format and rights workflow exist |

### 3.2 Clean-room implementation rules

- This document records observable behavior and Taption requirements. It does
  not reproduce VoxWeave implementation code.
- Implementers must work from this specification and Taption contracts, not
  port upstream functions line by line.
- New symbols use Taption vocabulary and ownership. Upstream module and schema
  names must not become Taption runtime APIs.
- Any candidate engine requires a fresh source and dependency audit recorded in
  the repository speech-AI skill before code is added.
- A public model catalog entry requires an exact source URL, immutable version,
  byte size, SHA-256, code license, weight license, redistribution permission,
  commercial-use permission, output-use terms, attribution text, and revocation
  status. `LicenseRef-Unknown` is never selectable in a public build.
- The archive must be scanned before release to prove no prohibited runtime,
  source, symbol, or model artifact was accidentally bundled.
- This is an engineering policy, not legal advice. Ambiguous rights stop the
  item rather than being interpreted optimistically.

## 4. Complete applicability inventory

The table below is the exhaustive product-level disposition of the audited
VoxWeave ideas.

| Source idea | Disposition | Taption requirement |
|---|---|---|
| Local-first inference | Adopt | Default and initial implementation; no network dependency |
| Preserve source output | Adopt | Create a new Voice Clip alternative; never overwrite source |
| Model/source SHA-256 | Adopt | Freeze and revalidate both before execution and publication |
| Immutable execution snapshot | Adopt | Persist exact source/model/parameter/selection identity per job |
| Up to four synchronized previews | Adopt with device adaptation | Four on capable iPad, two on compact/resource-limited devices; same source range |
| Original-versus-variants comparison | Adopt | Always include Original and loudness-matched A/B results |
| Pitch control | Adopt if engine capability exists | Capability-driven range; do not show unsupported control |
| F0 strategy selection | Adapt | Expose only approved engine strategies with localized labels |
| Retrieval/index blend | Adapt | Optional engine capability; index hash is part of model identity |
| Envelope/RMS blend | Adapt | Rename to understandable UI; normalized engine parameter |
| Consonant/protection control | Adapt | Advanced control only when the engine documents semantics |
| Clean/mixed/singing modes | Split | Clean voice first; mixed later; singing excluded initially |
| Selected-speaker conversion | Adopt after foundation | Use stored Taption diarization ranges and stable speaker IDs |
| Overlap policy | Adopt | Default `preserveOriginal`; explicit `transformAll` only when supported |
| Unknown-speaker policy | Adopt | Preserve original audio by default |
| Long-audio low-energy chunking | Adopt | Deterministic half-open sample ranges; single prepared session |
| Boundary fades | Adopt | Bounded equal-power crossfade inside selected ranges only |
| Single model load for all chunks | Adopt | Prepared engine session is job-scoped and reused |
| Exact output length alignment | Adopt and strengthen | Engine contract requires exact samples; bounded adapter repair is recorded |
| Loudness matching | Adopt | Preview fairness and final optional normalization; record applied values |
| Full output decode before publish | Adopt | Mandatory validation stage |
| Result manifest | Adopt | Project-relative Codable manifest with hashes and quality results |
| Add a converted audio track to video | Defer | Requires approved multi-audio-lane/export scope; never silently replace source audio |
| Real-time microphone conversion | Research only | Separate phase after offline engine/device proof |
| Record-then-transform test mode | Adopt later | Safer audition step before continuous monitoring |
| VAD plus input level gate | Adapt later | Reuse Taption VAD ownership; no third-party VAD import |
| Persistent warm real-time worker | Research only | Actor-owned session with thermal, route, and interruption handling |
| 0.25/0.5/1.0-second latency choices | Research target | Physical-device proof required; not a promise in initial UI |
| SOLA-style real-time stitching | Research concept | Independent native algorithm only after license/design review |
| Shared inference-resource exclusion | Adopt | Voice transform, STT, speaker analysis, export, and live audition coordinate resources |
| Folder batch conversion | Reject for mobile | Replace with selected project Voice Clips/segments queue |
| Watch folder | Reject | Not a mobile product workflow |
| Content-hash dedupe | Adopt | Same immutable request returns/reuses an existing valid artifact |
| File-stability waiting | Adapt for imports | Security-scoped import must finish and hash before admission |
| Failure isolation in batch | Adopt | One segment failure does not discard other completed alternatives |
| Cancel and retry | Adopt | Retry only failed/cancelled/interrupted jobs using the frozen snapshot |
| Durable job event history | Adopt minimally | Persist lifecycle/stage/result/error; no app-wide event database |
| SQLite as sole truth | Reject | Use Taption project schema and feature-owned asset store |
| Startup recovery | Adopt | Running becomes interrupted; verified checkpoint may be retried |
| Publication checkpoint | Adopt | Handle crash between file publication and manifest/project commit |
| Atomic same-volume publication | Adopt | Hidden sibling staging, validate, rename, then project install |
| Model registry | Adopt | Stable ID, engine, version, hashes, capabilities, license, device gate |
| Multiple index candidate resolution | Adapt | Ambiguity requires explicit choice; never guess |
| URL/catalog model install | Adopt only for curated catalog | Exact URL, size, hash, signature, rights, staging, atomic publish |
| Arbitrary `.pth` import | Reject in shipping v1 | Pickle/general checkpoint formats are not admitted |
| Model presets | Adopt | Preset records model and engine hashes; changed model requires reconfirmation |
| Explicit archive | Adapt | Final project assets use normal delete/export; recreatable cache uses bounded LRU |
| Rotating structured logs | Adopt concept | Unified logs plus bounded diagnostic export; never include voice content |
| Diagnostics without model/media contents | Adopt | Metadata, performance, hashes, state, and errors only |
| Authenticated loopback HTTP/WebSocket | Reject in app | Use typed in-process intents; App Intents may be a separate future feature |
| Idempotent request ID | Adopt | Same request ID and snapshot returns same job; mismatch is conflict |
| CLI | Reject | No shipping command-line service on iOS |
| Python/RVC subprocess isolation | Reject implementation | Native provider boundary replaces process boundary |
| Vocal separation and accompaniment remix | Blocked | Requires separate product scope and fully licensed weights/runtime |
| Voice model training | Reject | Not part of Voice Transformation; consented enrollment is separate FEAT-025 work |
| Public voice-model marketplace | Reject | No marketplace without separate safety, rights, moderation, and revocation design |

## 5. Relationship to current Taption product

### 5.1 Existing capabilities to reuse

- Local-first project behavior, exact source-frame truth, and on-device analysis.
- Existing VAD and speaker-diarization results; no new detector is introduced.
- Current Voice Script recordings as an input surface after they are copied from
  temporary URLs into a managed project asset store.
- Existing model-lifecycle principles: explicit download, progress,
  cancellation, integrity checks, cache ownership, and license review.
- Existing subtitle/video export semantics and future Voice Clip/audio-lane
  work tracked by the active product backlog.
- Existing build serialization, simulator validation, connected-device
  evidence, and release version rules.

### 5.2 Boundaries that must remain separate

| Existing meaning | Voice Transformation relationship |
|---|---|
| Subtitle | Text and exact timing are read-only inputs; never regenerated or retimed |
| Transcript | Not mutated |
| Speaker diarization | Supplies optional stable speaker ranges; is not rerun implicitly |
| `SpeakerVoiceProfile` | Recognition centroid only; never a transformation target |
| TTS `VoiceProfile` | May produce an input Voice Clip; not interchangeable with a target model |
| Voice Script recording | A possible source Voice Clip; original and archives are preserved |
| Voice Clip | Canonical install destination for a validated transformed artifact |
| Video source audio | Remains unchanged in v1 |
| Export | May select a transformed Voice Clip only after existing export ownership accepts it |

### 5.3 Backlog relationship

- FEAT-025 continues to own TTS engine replacement, consent enrollment, and
  Script-to-Speech. Voice Transformation consumes its resulting Voice Clip but
  does not become a synthesis engine.
- FEAT-026 continues to own dubbing tracks, voice library, and multi-language
  audio-lane semantics. Adding a transformed track to video waits for that
  contract.
- EXP-002 continues to own TTS provider selection. RVC-style conversion is a
  different engine family and needs a new candidate audit.
- This specification must receive a new action-item ID and CODEMAP entries only
  when the owner approves implementation. Writing this document does not start
  that feature or change the active queue.

## 6. Scope and release slices

### 6.1 MVP scope

The MVP transforms one managed local Voice Clip at a time with one curated,
preinstalled or explicitly downloaded model. It includes:

1. Fake-engine end-to-end vertical slice.
2. Curated model manifest, integrity, license, and device compatibility checks.
3. One provider-neutral native engine behind the approved protocol.
4. Original plus two or four synchronized previews.
5. Capability-driven parameters and user presets.
6. Offline full-clip transformation with deterministic long-form chunking.
7. Full output validation, manifest generation, and atomic project publication.
8. Save as Alternative, replace current Voice Clip selection, undo, redo, and
   project reopen.
9. Cancel, fail, retry, app-interruption recovery, and bounded cache cleanup.
10. Localized English/Korean UI, accessibility, diagnostics, and physical-device
    performance proof.

### 6.2 Post-MVP scope

- Transform selected speaker ranges using existing diarization evidence.
- Queue selected project segments with per-item failure isolation.
- Add a named transformed audio lane after FEAT-026/multi-lane ownership lands.
- Record-then-transform microphone audition.
- Continuous low-latency live audition only after separate thermal, route,
  latency, safety, and feedback proof.

### 6.3 Explicit non-goals

- Training, fine-tuning, or cloning a voice in this feature.
- Changing subtitle text, timing, translation, chapters, clips, or source audio.
- Importing arbitrary Python, PyTorch, `.pth`, `.pt`, pickle, or executable
  model packages.
- Running a local HTTP service, WebSocket server, desktop UI, CLI, or watch
  folder.
- Shipping VoxWeave, RVC WebUI, Qt, FastAPI, Python, FFmpeg, or their source.
- Automatic cloud fallback.
- Vocal separation, accompaniment remix, singing conversion, lip sync, public
  model sharing, marketplace, or impersonation discovery.
- Claiming iPhone/iPad support from a simulator or from upstream Windows tests.

## 7. User workflows

### 7.1 Entry and eligibility

The Voice menu exposes **음성 변환 / Voice Transformation** only when the
current project has at least one managed Voice Clip and the device can run or
download an approved engine/model. If no input exists, the empty state offers
Record Voice, Import Voice Clip, or return to Voice Script. If the device is
unsupported, the UI explains the exact requirement and does not show controls
that can never run.

The first screen shows:

- input clip name, duration, language if known, and source kind;
- current target model, provenance badge, installed/size state, and license
  summary;
- a model selector filtered by device and license eligibility;
- Original and variant slots A-D;
- only the controls declared by the selected engine capability descriptor;
- storage estimate, expected execution class, and local-processing statement;
- Preview and Transform actions.

### 7.2 Preview workflow

1. The user selects a clip and target model.
2. Default preview range is the selected subtitle/Voice Script sentence. If no
   sentence owns the clip, use a 10-second range centered on the playhead and
   clamped to the clip.
3. The user stores up to four parameter variants. Resource-limited devices show
   two without changing project interoperability.
4. Preview captures one source hash and one exact frame/sample range for all
   variants.
5. Original is decoded from the same range. Variants are rendered sequentially
   through one prepared model session and loudness matched for comparison.
6. The UI allows immediate Original/A/B/C/D switching. Switching playback never
   reruns inference.
7. Changing input, model, model hash, range, or effective parameters invalidates
   only the affected preview cache entries.
8. The chosen variant becomes the proposed full-transform parameters. A preview
   is never silently installed as a project artifact.

### 7.3 Full transformation workflow

1. User chooses Transform.
2. Preflight calculates source identity, frame/sample mapping, model identity,
   storage requirement, and effective capabilities.
3. The coordinator persists a frozen job snapshot and queues it.
4. UI presents stage, determinate progress when possible, elapsed time, local
   processing state, and Cancel.
5. Completion opens a comparison screen with Original and Result.
6. The user chooses one explicit result action:
   - **Save as Alternative**: keep current selection and add a versioned clip;
   - **Use This Version**: add the alternative and select it in one undoable
     mutation;
   - **Export Audio**: export a copy without changing the project;
   - **Discard**: remove unpublished output and manifest.
7. Closing the screen before a choice keeps the validated result in a bounded
   pending-results area for the current project; it does not select it.

### 7.4 Selected-speaker workflow

This workflow is enabled only when the project contains compatible stored
speaker analysis for the exact source media identity.

1. User selects one or more stable speaker IDs and previews the mask.
2. Unknown regions and overlap regions are preserved by default.
3. The user may choose Transform Overlap only if the engine supports it and the
   UI describes that multiple voices may be transformed together.
4. The pipeline transforms only selected half-open sample ranges. Boundary
   crossfades remain inside those ranges.
5. Every unselected source sample is copied unchanged into the PCM assembly.
6. Result manifest records analysis provenance, selected IDs, ranges, overlap
   policy, and any skipped range.
7. Stale speaker analysis disables Run and offers explicit re-analysis. It is
   never recomputed as a side effect of transformation.

### 7.5 Cancel, retry, and recovery workflow

- Cancel is effective at every cancellable stage. Visible status changes to
  Cancelling immediately, engine cancellation is requested once, and project
  state remains unchanged.
- A queued job cancels without preparing an engine.
- A published but not project-installed result is reconciled from its
  checkpoint after restart. It is either restored as a validated pending result
  or deleted; it is never installed implicitly.
- An active job at app termination becomes Interrupted. Retry creates a new job
  linked to the original and reuses only checkpoints whose complete signature
  still matches.
- Retry is allowed only for Failed, Cancelled, or Interrupted jobs. Completed
  jobs are reused by immutable request identity instead of retried.

## 8. Ownership and proposed source layout

Before implementation, register these owners and focused tests in
`docs/project_reference/CODEMAP.md`. Paths are proposed boundaries, not
authorization to create all files at once.

| Responsibility | Primary owner |
|---|---|
| UI state, intents, navigation, job presentation | `ios/Taption/UI/Release/Features/VoiceTransformation/` |
| Engine protocol and native media pipeline | `ios/Taption/Core/Release/Speech/VoiceTransformation/` |
| Pure capability, chunk, mapping, selection, cache-key policies | `ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/VoiceTransformation/` |
| Project schema, codec, migration, managed asset store | `ios/Taption/Core/Common/Project/VoiceTransformation/` |
| App composition/result application only | `ios/Taption/UI/Release/ContentViewModel+VoiceTransformation.swift` |
| User-visible strings | `Language/screens/voice_transformation.json` plus generated resources |
| UI tests | `ios/TaptionTests/UI/VoiceTransformation*Tests.swift` |
| Core and persistence tests | `ios/TaptionTests/Core/VoiceTransformation*Tests.swift` |
| Package policy tests | `ios/Packages/TaptionSpeechPolicy/Tests/TaptionSpeechPolicyTests/VoiceTransformation*Tests.swift` |
| Physical evidence | `ios/Reports/` and the active release handoff cycle |

### 8.1 Concrete file plan

```text
ios/Taption/UI/Release/Features/VoiceTransformation/
├── VoiceTransformationCoordinator.swift
├── VoiceTransformationPresentationState.swift
├── VoiceTransformationIntent.swift
├── VoiceTransformationPanelView.swift
├── VoiceTransformationPreviewView.swift
├── VoiceTransformationModelPickerView.swift
├── VoiceTransformationParameterView.swift
└── VoiceTransformationResultView.swift

ios/Taption/Core/Release/Speech/VoiceTransformation/
├── VoiceTransformationEngine.swift
├── VoiceTransformationEngineRegistry.swift
├── VoiceTransformationJobCoordinator.swift
├── VoiceTransformationJobStore.swift
├── VoiceTransformationPipeline.swift
├── VoiceTransformationPreparedSession.swift
├── VoiceTransformationArtifactValidator.swift
├── VoiceTransformationArtifactPublisher.swift
├── VoiceTransformationPreviewCache.swift
├── VoiceTransformationResourceScheduler.swift
└── VoiceTransformationDiagnostics.swift

ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/VoiceTransformation/
├── VoiceTransformationCapabilities.swift
├── VoiceTransformationChunkPolicy.swift
├── VoiceTransformationFrameSampleMap.swift
├── VoiceTransformationSpeakerMaskPolicy.swift
├── VoiceTransformationRequestIdentity.swift
└── VoiceTransformationResourcePolicy.swift

ios/Taption/Core/Common/Project/VoiceTransformation/
├── VoiceTransformationProjectManifest.swift
├── VoiceTransformationProjectAssetStore.swift
├── VoiceTransformationProjectCodec.swift
└── VoiceTransformationProjectMigration.swift
```

Only introduce files required by the current implementation phase. Do not turn
the proposed layout into an empty scaffold.

### 8.2 Ownership invariants

- `VoiceTransformationCoordinator` owns feature navigation and user intents.
- `VoiceTransformationJobCoordinator` owns job state, queueing, cancellation,
  retry, recovery, and progress publication.
- `VoiceTransformationEngine` owns inference only. It cannot write project
  state, publish final files, or select UI controls.
- `VoiceTransformationPipeline` owns decode-to-validated-staged-artifact.
- `VoiceTransformationArtifactPublisher` owns atomic file publication and its
  checkpoint.
- `VoiceTransformationProjectAssetStore` owns project-relative durable assets,
  manifests, alternatives, and migrations.
- `VoiceTransformationResourceScheduler` arbitrates inference resources with
  STT, diarization, waveform/background analysis, and export.
- `ContentViewModel` constructs owners, routes intents, projects immutable
  presentation state, and applies one validated result. It owns none of the
  feature's state machine, cache, retry, debounce, model download, or storage.

## 9. Provider-neutral Swift contracts

The following signatures are normative API shapes. Naming may change during
CODEMAP registration, but responsibilities and data flow may not collapse.

```swift
protocol VoiceTransformationEngine: Sendable {
    var descriptor: VoiceTransformationEngineDescriptor { get }

    func inspectModel(
        _ model: VoiceTransformationModelSnapshot,
        device: VoiceTransformationDeviceProfile
    ) async throws -> VoiceTransformationCapabilities

    func prepare(
        model: VoiceTransformationModelSnapshot,
        parameters: VoiceTransformationParameters,
        device: VoiceTransformationDeviceProfile
    ) async throws -> any PreparedVoiceTransformationSession
}

protocol PreparedVoiceTransformationSession: Sendable {
    var effectiveCapabilities: VoiceTransformationCapabilities { get }

    func transform(
        _ request: VoiceTransformationChunkRequest,
        progress: @Sendable (VoiceTransformationEngineProgress) -> Void
    ) async throws -> VoiceTransformationChunkResult

    func cancel() async
    func finish() async
}
```

```swift
struct VoiceTransformationChunkRequest: Sendable {
    let jobID: UUID
    let chunkID: UUID
    let sourceSampleRange: Range<Int64>
    let canonicalSampleRate: Int
    let canonicalChannelCount: Int
    let inputPCMURL: URL
    let expectedSampleCount: Int64
}

struct VoiceTransformationChunkResult: Sendable {
    let chunkID: UUID
    let outputPCMURL: URL
    let sampleRate: Int
    let channelCount: Int
    let sampleCount: Int64
    let engineMetrics: VoiceTransformationEngineMetrics
}
```

Engine rules:

- Input and output use an app-owned canonical PCM interchange format. The
  engine never receives source project paths.
- `prepare` verifies the exact model snapshot and allocates its resources once.
- All chunks for one job use the same prepared session.
- `transform` cannot alter canonical timing. If the raw model cannot honor the
  expected sample count, the engine must either return a documented bounded
  repair proposal or fail `outputDurationMismatch`.
- `cancel` and `finish` are idempotent. `finish` is called exactly once in a
  `defer` path after successful prepare.
- No UI, project, undo, file-export, network, or global singleton access is
  permitted inside the engine.

## 10. Core data model

### 10.1 Engine descriptor and capabilities

```swift
struct VoiceTransformationEngineDescriptor: Codable, Hashable, Sendable {
    let engineID: String
    let engineVersion: String
    let displayNameLocalizationKey: String
    let implementationKind: ImplementationKind // fake, coreML, onnx, otherApprovedNative
    let licenseRecordID: String
}

struct VoiceTransformationCapabilities: Codable, Equatable, Sendable {
    let supportedSampleRates: Set<Int>
    let supportedChannelCounts: Set<Int>
    let pitchSemitoneRange: ClosedRange<Int>?
    let pitchStrategies: [PitchStrategy]
    let supportsRetrievalIndex: Bool
    let supportsEnvelopeBlend: Bool
    let supportsConsonantProtection: Bool
    let supportedContentModes: Set<ContentMode>
    let supportsSelectedSpeakerMask: Bool
    let supportsOverlappingVoices: Bool
    let maximumChunkSamples: Int64
    let recommendedChunkSamples: Int64
    let supportsRealtimeAudition: Bool
}
```

The UI renders from `VoiceTransformationCapabilities`; it never checks an
engine name to decide which controls exist.

### 10.2 Model manifest

```swift
struct VoiceTransformationModelManifest: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let stableID: String
    let displayName: String
    let engineID: String
    let modelVersion: String
    let modelByteCount: Int64
    let modelSHA256: String
    let modelDownloadURL: URL?
    let indexByteCount: Int64?
    let indexSHA256: String?
    let indexDownloadURL: URL?
    let sourceURL: URL
    let author: String
    let codeLicenseSPDX: String
    let weightLicenseSPDX: String
    let commercialUseAllowed: Bool
    let redistributionAllowed: Bool
    let generatedOutputUseAllowed: Bool
    let attributionText: String?
    let voiceSubject: VoiceSubjectDeclaration
    let consentReceiptRequired: Bool
    let supportedLanguages: [String]
    let nativeSampleRate: Int
    let declaredCapabilities: VoiceTransformationCapabilities
    let minimumOSVersion: String
    let minimumDeviceTier: VoiceTransformationDeviceTier
    let minimumFreeStorageBytes: Int64
    let revokedAt: Date?
    let revocationReason: String?
}
```

Admission fails unless schema, IDs, URLs, sizes, all hashes, engine ID,
capabilities, rights, device policy, and optional signature validate. A catalog
manifest cannot elevate a runtime-discovered capability; effective capability
is the safe intersection of manifest, engine inspection, and device policy.

### 10.3 Model state

```text
notInstalled -> downloading -> verifying -> publishing -> ready
      |              |             |            |
      +-----------> failed <--------+------------+
ready -> updateAvailable -> downloading
ready -> revoked
ready -> corrupt
ready -> unsupportedDevice
ready -> licenseBlocked
```

- A ready model is addressed by stable ID plus exact model/index hashes.
- Download uses an external sibling staging area, verifies size/hash/schema and
  native safe format, then publishes under a short model-root transaction.
- Clear or revocation wins over an older in-flight install through a generation
  token.
- An installed file changing on disk produces `corrupt`; it is never silently
  accepted as a newer model.
- An arbitrary model with ambiguous index candidates is not guessed.

### 10.4 Parameters

```swift
struct VoiceTransformationParameters: Codable, Hashable, Sendable {
    let pitchSemitones: Int?
    let pitchStrategy: PitchStrategy?
    let retrievalBlend: Double?
    let envelopeBlend: Double?
    let consonantProtection: Double?
    let contentMode: ContentMode
    let loudnessPolicy: LoudnessPolicy
}
```

Normalization rules:

- Unsupported optional fields become `nil`; the UI cannot set them.
- Values outside the effective capability range are rejected, not clamped
  silently.
- Floating-point values are finite and encoded in a stable normalized form for
  request identity.
- A preset stores normalized parameters, engine ID/version, model ID/hash,
  index hash, creation date, and schema version.
- A preset whose engine/model/hash changes becomes `needsReconfirmation`; it
  does not automatically run against the replacement.

### 10.5 Input snapshot

```swift
struct VoiceTransformationInputSnapshot: Codable, Hashable, Sendable {
    let projectID: UUID
    let projectGeneration: Int64
    let sourceClipID: UUID
    let sourceArtifactID: UUID
    let sourceRelativePath: String
    let sourceByteCount: Int64
    let sourceSHA256: String
    let sourceFrameRange: Range<Int64>
    let sourceFPSNumerator: Int32
    let sourceFPSDenominator: Int32
    let canonicalSampleRate: Int
    let canonicalChannelCount: Int
    let expectedSampleCount: Int64
    let speakerAnalysisIdentity: String?
}
```

No absolute path or security-scoped URL is persisted. URLs are resolved by the
project asset store from project-relative identity at execution time.

### 10.6 Job snapshot and request identity

```swift
struct VoiceTransformationJobSnapshot: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let jobID: UUID
    let requestID: UUID
    let createdAt: Date
    let appVersion: String
    let appBuild: String
    let input: VoiceTransformationInputSnapshot
    let engine: VoiceTransformationEngineDescriptor
    let model: VoiceTransformationModelSnapshot
    let parameters: VoiceTransformationParameters
    let selectedSpeakerIDs: [String]
    let overlapPolicy: VoiceTransformationOverlapPolicy
    let outputIntent: VoiceTransformationOutputIntent
    let requestDigest: String
}
```

`requestDigest` is SHA-256 over a canonical encoding of every result-affecting
field except job ID, request ID, and creation time. Equal digest plus validated
existing artifact may reuse a result. Equal request ID with a different digest
is `requestIdentityConflict`.

## 11. Frame and sample truth

Voice Transformation must be lossless with respect to project timing even when
the engine uses a different internal sample rate.

### 11.1 Canonical mapping

Let source frame rate be the exact rational `fpsNumerator / fpsDenominator` and
canonical sample rate be `sampleRate`. Mapping uses integer rational arithmetic,
never `Double` seconds:

```text
sampleAtFrame(frame) = roundHalfAwayFromZero(
    frame * sampleRate * fpsDenominator / fpsNumerator
)
```

The implementation must use the repository's existing authoritative
frame/CMTime quantization policy if it differs; there may be only one source of
frame truth. The mapping owner must prove monotonicity and exact results for
23.976, 24, 25, 29.97, 30, 50, 59.94, and 60 fps at every supported sample
rate.

Every range is half-open `[start, end)`. The expected sample count is
`sampleAtFrame(end) - sampleAtFrame(start)`. A transformed artifact installs at
the exact same frame range. Subtitle boundaries and project duration never
derive back from rounded audio seconds.

### 11.2 Engine-rate conversion

1. Decode the input range to canonical interleaved or planar PCM owned by the
   app.
2. If required, resample to the engine's native rate with deterministic
   AVFoundation conversion parameters.
3. Record the native input sample count and rational mapping.
4. Transform the chunk.
5. Resample back to the canonical rate.
6. Require exact canonical output samples. A bounded difference caused only by
   converter latency may be repaired by deterministic trim/pad recorded in the
   manifest. A semantic duration change fails.
7. Never time-stretch speech or move a subtitle to hide an engine mismatch.

### 11.3 Alignment acceptance

- Final canonical sample count equals expected count exactly.
- Installed start and end frames equal the input snapshot exactly.
- No sample range is duplicated or omitted across chunks.
- Selected-speaker assembly leaves all unselected ranges sample-identical in
  the canonical intermediate representation.
- Preview Original and every variant use identical source sample ranges.

## 12. Job lifecycle and persistence

### 12.1 Lifecycle states

```text
draft
  -> validating
  -> queued
  -> running
       stages:
       preflight
       decoding
       analyzingSelection
       planningChunks
       preparingEngine
       transforming
       assembling
       loudnessMatching
       validatingOutput
       preparingPublication
       publishing
       reconcilingPublication
  -> completed

Any nonterminal state -> cancelling -> cancelled
Any running stage -> failed
App/process interruption while active -> interrupted
```

`queued`, `running`, `completed`, `failed`, `cancelled`, and `interrupted` are
lifecycle states. Stage is a separate field. A stage cannot publish a terminal
lifecycle state. A job emits exactly one terminal transition.

### 12.2 Durable job record

```swift
struct VoiceTransformationJobRecord: Codable, Sendable {
    let snapshot: VoiceTransformationJobSnapshot
    var lifecycle: VoiceTransformationJobLifecycle
    var stage: VoiceTransformationJobStage
    var progress: Double
    var detailCode: String?
    var retryOfJobID: UUID?
    var cancellationRequestedAt: Date?
    var checkpoint: VoiceTransformationCheckpoint?
    var result: VoiceTransformationResultReference?
    var failure: VoiceTransformationFailure?
    var createdAt: Date
    var updatedAt: Date
}
```

Persistence is a small feature-owned atomic Codable store under Application
Support for active job records and the project manifest for installed results.
Do not introduce SQLite solely to imitate the desktop reference. On launch:

- queued jobs remain queued only if the user has not closed/deleted their
  project and all identities still validate;
- active jobs become interrupted;
- a publication checkpoint is reconciled before its job is exposed;
- handlers and owners must exist before recovery begins;
- missing/corrupt state fails closed and cannot mutate a project.

### 12.3 Progress contract

Progress is monotonic for a single job. Stage weights are based on measurable
work and normalized to one:

| Stage | Default weight |
|---|---:|
| preflight/decode | 0.10 |
| selection/chunk plan | 0.05 |
| prepare engine | 0.10 |
| transform chunks | 0.55 |
| assemble/loudness | 0.08 |
| validate | 0.07 |
| publish/reconcile | 0.05 |

If the engine reports per-chunk units, transformation progress is completed
samples over total planned samples. The UI must never invent an ETA before the
engine has enough measured work. ETA, when present, is labeled an estimate and
does not replace stage/progress.

### 12.4 Cancellation contract

- The coordinator owns one cancellation token per job.
- UI cancellation updates presentation state synchronously in the owning main
  actor callback.
- Every I/O loop, chunk boundary, engine callback, validation pass, and publish
  boundary checks cancellation.
- Once the atomic final rename has begun, reconciliation finishes; cancellation
  may prevent project installation but cannot leave a partial file.
- A source output path that existed before the job is never removed.
- Staging created by the job is removed in a `defer` path. Only metadata needed
  to explain the failure is retained.
- Engine teardown is idempotent and bounded; an unresponsive engine becomes a
  failure without blocking the UI actor.

### 12.5 Retry contract

Retry creates a new job ID and request ID with `retryOfJobID`, while carrying
the original frozen snapshot. Before queueing it revalidates the source,
engine, model, index, license, device, and storage. Any mismatch requires a new
user submission. Verified decoded/chunk checkpoints may be reused only when
their checkpoint signature equals the full request digest and stored file
hashes.

## 13. Media pipeline

### 13.1 Ordered pipeline

```text
Resolve managed source
  -> Verify source identity and project generation
  -> Verify engine/model/index/license/device/storage
  -> Decode exact frame range to canonical PCM
  -> Resolve optional speaker mask from stored analysis
  -> Plan deterministic chunks
  -> Prepare one engine session
  -> Transform selected chunk ranges
  -> Resample and align exact sample counts
  -> Assemble original and transformed ranges
  -> Apply bounded boundary crossfades
  -> Apply optional loudness policy
  -> Encode staged output
  -> Full decode and quality validation
  -> Write result manifest
  -> Atomically publish artifact and manifest
  -> Present result
  -> Explicitly install with one project mutation
```

No later stage may reinterpret an earlier semantic result. In particular,
output alignment cannot change the subtitle/frame range, and project install
cannot rerun inference.

### 13.2 Input admission

MVP input is a managed project Voice Clip whose bytes are stable and readable.
For imported audio, the import owner must copy the security-scoped source into
the project store and finish hashing before a transformation job can be made.
Supported containers/codecs are those AVFoundation can fully decode on the
current OS. A file extension alone is not evidence of support.

Admission records:

- project and clip identity;
- project-relative path;
- byte count and SHA-256;
- media format, duration, channel layout, and sample rate;
- exact owning frame range;
- decode probe result;
- source provenance and consent/rights declaration when applicable.

### 13.3 Chunk planning

Chunking is a pure deterministic policy. The engine provides maximum and
recommended samples; device policy may choose a smaller bound.

1. Clips at or below the effective maximum use one chunk.
2. Longer clips use target-sized chunks and search a bounded window around each
   target for a low-energy boundary.
3. Search energy is computed from the canonical PCM with a fixed window/hop and
   stable tie-break: minimum energy, then closest to target, then earliest.
4. If no candidate meets the silence threshold, split at the target sample.
5. Chunk source ranges are ordered, half-open, contiguous, non-empty, and cover
   the exact full input range once.
6. Selected-speaker masks may create subranges, but the final assembly plan
   still covers every source sample once.
7. One prepared model session processes all chunks sequentially unless the
   engine explicitly declares safe bounded concurrency and device policy allows
   it. Initial policy is serial.

Suggested starting policy, subject to engine/device proof:

- long-form threshold: 90 seconds;
- target chunk duration: 45 seconds;
- boundary search radius: 5 seconds;
- energy window: 20 ms;
- crossfade: 20 ms, reduced to at most one quarter of the shorter adjacent
  selected range.

These values are Taption defaults, not imported implementation constants. Unit
tests must make them configurable and prove every boundary invariant.

### 13.4 Selected speaker and overlap policy

Speaker ranges come from the compatible stored diarization asset for the same
source identity. Convert frame ranges to canonical samples through the one
mapping policy, union ranges for selected stable speaker IDs, and normalize
them into ordered disjoint half-open ranges.

```swift
enum VoiceTransformationOverlapPolicy: String, Codable, Sendable {
    case preserveOriginal
    case transformSelectedMixture
}
```

- `preserveOriginal`: any range labeled with more than one simultaneous speaker
  remains original, even if one selected speaker is present.
- `transformSelectedMixture`: transform an overlap if at least one selected
  speaker is present. This is hidden unless engine capability allows it.
- Unknown/unvoiced ranges remain original.
- Boundary fades cannot bleed transformed audio outside a selected range.
- An empty final mask is an actionable validation result, not a successful
  no-op artifact.

### 13.5 Preview generation

- Default preview is 10 seconds; minimum useful preview is 2 seconds and maximum
  is 15 seconds.
- Subtitle/Voice Script ownership wins for range selection, then playhead
  centering, then clip start fallback.
- All variants share source hash, exact range, model snapshot, decode, and
  prepared session.
- Variant inference is sequential and cancellable. Completion of one variant
  cannot publish another's parameters.
- Original and results are normalized only for comparison playback; raw final
  transformation uses the selected final loudness policy.
- Cache key is the full request digest plus exact preview range and preview
  pipeline version.
- Cache hit still validates file existence, byte count, hash, decode, and
  expected sample count.

### 13.6 Output quality validation

Publication requires all of the following:

1. Output file exists, is non-empty, and is inside the job staging root.
2. Container and codec are the requested approved output format.
3. Full sequential decode succeeds to end of stream.
4. Decoded sample rate/channel count match the canonical contract.
5. Decoded sample count equals expected count exactly.
6. All decoded samples are finite.
7. No unintended all-silence output when the selected source has voiced energy.
8. True peak does not exceed -1 dBTP after a requested normalization stage; if
   normalization is off, clipping is an explicit validation failure.
9. Chunk joins pass discontinuity checks relative to local source/output
   energy, with no missing or duplicate samples.
10. Output SHA-256 and byte count are calculated after validation.
11. Manifest encodes the same identity and quality results.
12. A decode of the published final file matches the staged validation record.

### 13.7 Atomic publication

Use a job-specific staging directory outside the canonical managed asset root
for expensive writes. After validation:

1. Create a hidden sibling staging directory on the same volume as the final
   project asset destination.
2. Copy the validated output and manifest into it.
3. Verify copied byte counts and SHA-256.
4. Acquire the feature asset-root transaction lock.
5. Revalidate project/source/model generation and cancellation.
6. Write a `prepared` publication checkpoint atomically.
7. Rename the prepared artifact bundle to a unique final relative path.
8. Write a `published` checkpoint containing final path and hashes.
9. Release the lock.
10. Re-decode the final file or verify the same-volume rename identity according
    to policy.
11. Offer result installation. Project mutation is still separate.

Final names are unique and content-addressed; existing files are never replaced
by default. A crash after step 7 is reconciled from the checkpoint on launch.

## 14. Result and project persistence

### 14.1 Result manifest

Every validated result stores a project-relative manifest with at least:

```json
{
  "schemaVersion": 1,
  "artifactID": "UUID",
  "requestDigest": "64-lowercase-hex",
  "createdAt": "ISO-8601",
  "app": {"version": "00.00.00", "build": "0"},
  "input": {
    "projectID": "UUID",
    "clipID": "UUID",
    "artifactID": "UUID",
    "relativePath": "VoiceClips/source.m4a",
    "sha256": "64-lowercase-hex",
    "byteCount": 1,
    "startFrame": 0,
    "endFrame": 600,
    "fpsNumerator": 60000,
    "fpsDenominator": 1001,
    "sampleRate": 48000,
    "channelCount": 1,
    "sampleCount": 480480
  },
  "engine": {
    "id": "approved.engine",
    "version": "1.0.0",
    "implementation": "coreML"
  },
  "model": {
    "id": "curated.model",
    "version": "1",
    "modelSHA256": "64-lowercase-hex",
    "indexSHA256": null,
    "licenseRecordID": "license-record-id"
  },
  "parameters": {
    "pitchSemitones": 0,
    "pitchStrategy": "engineDefault",
    "retrievalBlend": null,
    "envelopeBlend": null,
    "consonantProtection": null,
    "contentMode": "cleanVoice",
    "loudnessPolicy": "matchSource"
  },
  "selection": {
    "speakerIDs": [],
    "overlapPolicy": "preserveOriginal",
    "analysisIdentity": null,
    "ranges": []
  },
  "chunks": [],
  "alignment": {
    "expectedSamples": 480480,
    "decodedOutputSamples": 480480,
    "trimmedSamples": 0,
    "paddedSamples": 0
  },
  "quality": {
    "fullDecodePassed": true,
    "finiteSamplesPassed": true,
    "durationPassed": true,
    "peakDBTP": -1.2,
    "joinCheckPassed": true
  },
  "output": {
    "relativePath": "VoiceTransformation/Artifacts/UUID/result.m4a",
    "manifestRelativePath": "VoiceTransformation/Artifacts/UUID/manifest.json",
    "sha256": "64-lowercase-hex",
    "byteCount": 1,
    "sampleRate": 48000,
    "channelCount": 1,
    "sampleCount": 480480
  }
}
```

The production codec uses strong Codable types, not untyped JSON dictionaries.
Unknown future fields remain forward-compatible according to the project codec
policy; unsupported schema versions fail closed without harming the project.

### 14.2 Project manifest extension

```swift
struct VoiceTransformationProjectState: Codable, Equatable, Sendable {
    var schemaVersion: Int
    var artifactsByID: [UUID: VoiceTransformationInstalledArtifact]
    var alternativeIDsBySourceClipID: [UUID: [UUID]]
    var selectedAlternativeIDBySourceClipID: [UUID: UUID]
}
```

Installed artifact records source clip identity, result manifest path, output
path/hash, model/engine provenance summary, creation time, and optional user
label. They never embed model weights, absolute paths, task logs, or raw PCM.

Installation is one project transaction:

1. Confirm result still validates and source clip still exists.
2. Add or reuse the installed artifact by request digest.
3. Add it to the source clip's ordered alternatives.
4. Optionally change selected alternative.
5. Publish post-cache state before the input callback returns.
6. Register one undo action restoring selection and removing only a newly added
   unreferenced artifact record. Durable bytes may be garbage-collected after
   undo history no longer references them.
7. Save once.

### 14.3 Migration

Project files without Voice Transformation state decode to an empty v1 state.
Migration never scans media or invents transformed artifacts. A future schema
change must provide fixture-backed decode for every supported previous version,
round-trip tests, and fail-closed handling for corrupt paths/hashes.

## 15. Model lifecycle and catalog

### 15.1 Safe artifact formats

Shipping builds accept only engine-specific native, data-only formats that an
approved loader can validate without executing model-controlled code. A model
package must declare tensor names, shapes, dtypes, versions, and maximum memory
before allocation. PyTorch pickle-based `.pth`/`.pt` and arbitrary Python
packages are rejected. Core ML packages must be precompiled or compiled through
an app-owned bounded workflow and still pass manifest/hash checks. Any ONNX
candidate requires separate runtime and operator/license approval.

### 15.2 Curated catalog contract

The catalog is versioned, signed or shipped with the app, and contains only
records that pass the complete model manifest. Download rules:

- HTTPS only, no redirects to a different unapproved origin;
- exact expected bytes and SHA-256;
- sufficient free space for download, verification, publication, and reserve;
- background task expiration and cancellation awareness;
- expensive download/write outside the canonical model-root lock;
- short atomic publish transaction with generation check;
- pre-existing exact hash is reused;
- same stable ID with different bytes is an explicit version/update, never a
  silent replacement;
- partial or failed staging is removed;
- revocation disables new jobs and explains whether existing project audio can
  still be played/exported.

### 15.3 Consent and voice-subject records

Every target model declares one of:

```swift
enum VoiceSubjectDeclaration: Codable, Hashable, Sendable {
    case syntheticNoRealSubject
    case licensedPerformer(subjectID: String)
    case userEnrolled(profileID: UUID, consentReceiptID: UUID)
    case fictionalCharacter(rightsRecordID: String)
}
```

Real-person, user-enrolled, and character models require a durable rights or
consent record before use. The record includes subject/rights-holder identity,
scope, acquisition time, revocation state, engine/model hashes, permitted use,
and reviewed terms. Raw enrollment audio is encrypted and separately deletable.
Revocation prevents new generation immediately and follows the product's
explicit policy for already generated local artifacts.

### 15.4 Presets

Presets are user-owned metadata, not model packages. They contain:

- stable preset ID and localized user label;
- engine ID/version;
- model ID/version/hash and optional index hash;
- normalized parameters and content mode;
- optional preferred speaker mapping;
- creation/update timestamps and schema version.

Loading a stale preset shows the changed fields and requires confirmation.
Unsupported fields are shown as unavailable; they are not silently mapped to
unrelated engine controls.

## 16. Resource, concurrency, and performance policy

### 16.1 Resource coordinator

Voice Transformation participates in one app-owned resource arbitration
contract. Initial exclusivity policy:

| Concurrent operation | Voice transform behavior |
|---|---|
| Subtitle editing/playback | Allowed; inference must not block main actor or audio playback |
| Auto Caption/STT model run | Queue one of the inference jobs according to explicit priority |
| Speaker analysis | Queue one; reuse completed evidence only |
| Waveform/background media analysis | May run if measured memory/thermal policy permits |
| Subtitle/video export | Queue transform or export; no shared artifact mutation |
| Model download | May proceed if I/O and storage policy permits; no model publication race |
| Live audition | Mutually exclusive with offline transform |
| App background expiration | Checkpoint then cancel/interrupted according to stage |

The scheduler is an actor. It grants typed leases with priority, memory class,
thermal requirement, and cancellation. No caller blocks the main actor on a
file lock, model load, decode, hash, copy, or inference operation.

### 16.2 Device tiers

Exact tier mapping is measured and recorded before a real engine ships:

| Tier | Intended behavior |
|---|---|
| unsupported | Feature hidden or explanatory unavailable state |
| baseline | Two previews, smaller chunks, one job, conservative cache |
| capable | Four previews, normal chunks, one job |
| highPerformance | Four previews and optional later live-audition eligibility |

Tier depends on concrete device family, RAM, Neural Engine/GPU capability,
available storage, OS, thermal state, and engine/model manifest. It must not be
guessed from screen size.

### 16.3 Physical acceptance budgets

Before model approval, the engine/model pair must pass on the minimum declared
device and the representative high-end iPad/iPhone:

- main-thread input/render work p95 <= 4.17 ms during progress and preview
  playback; no synchronous model/file I/O on the main actor;
- Cancel visible-state response <= 100 ms and engine cancellation acknowledgement
  <= 500 ms at a chunk boundary;
- engine resources released <= 2 seconds after cancel/completion;
- 10-second preview first playable result <= 3 seconds on high-performance tier
  and <= 8 seconds on baseline tier, or the model is not labeled interactive;
- offline real-time factor <= 1.0 on high-performance tier and <= 2.0 on the
  minimum supported tier for a 5-minute clean-speech fixture;
- peak additional resident memory <= 600 MiB on high-performance tier and <=
  350 MiB on baseline, subject to a stricter measured jetsam-safe limit;
- after completion/cancel, resident memory returns to within 10% of pre-job
  baseline within 30 seconds, excluding documented reusable engine residency;
- do not start a new job at thermal `serious`; cancel safely at `critical`;
- 30-minute repeated preview/transform cycle produces no monotonic memory,
  staging, file-descriptor, or cache growth;
- playback, timeline drag, subtitle focus, and app navigation remain responsive.

These are admission gates, not promises that an unselected engine can meet.

### 16.4 Preview cache and storage

Final installed Voice Clips are project assets, not cache. Pending results are
user-visible, project-scoped, and capped by count/age with explicit resolution.
Only recreatable previews and decoded intermediates use cache.

Initial conservative cache policy:

| Resource | Baseline | Capable/high-performance |
|---|---:|---:|
| Preview results | 128 MiB / 16 entries | 256 MiB / 32 entries |
| Decoded PCM scratch | Job-scoped, deleted on terminal | Job-scoped, deleted on terminal |
| Failed audio staging | 0 retained | 0 retained |
| Diagnostic metadata | 10 MiB rotating total | 10 MiB rotating total |

Every cache has byte and count bounds, admission rejection for an oversize
entry, canonical-root transaction safety, stale/malformed entry cleanup, LRU
trim, memory-pressure purge, model/source generation invalidation, and tests for
store/lookup/clear races. Cache clear never deletes user-owned project assets,
model files, consent records, or opaque system Core ML/E5RT directories.

## 17. UI specification

### 17.1 Information architecture

```text
Voice
└── Voice Transformation
    ├── Input
    ├── Target Voice
    ├── Preview (Original, A-D)
    ├── Parameters
    ├── Speaker Selection (when eligible)
    ├── Transform
    ├── Job Progress
    └── Result / Alternatives
```

Use the same shared popup viewport, safe-area, margins, scrolling, and compact
policies as other primary Taption panels. iPad and iPhone may expose different
numbers of simultaneous preview cards, but the project data is identical.

### 17.2 Controls

| Control | Rule |
|---|---|
| Input selector | Managed Voice Clips only; source identity and duration visible |
| Target model | Eligible curated models only; install state and provenance visible |
| Original/A-D | Same exact range; disabled until rendered; accessibility labels include variant |
| Pitch | Show only with declared range; integer semitones |
| Pitch method | Advanced section; engine-localized strategies only |
| Retrieval | Show only when model has an admitted index and engine supports it |
| Voice balance | User-facing name for envelope blend; help text explains source/target balance |
| Detail protection | Advanced; help text explains consonant/noise tradeoff |
| Content mode | Only supported values; MVP defaults to Clean Voice |
| Speakers | Stable S1-S4 or named project speakers from stored analysis |
| Overlap | Default Preserve Original; advanced option gated by capability |
| Preview | Disabled until every snapshot field validates |
| Transform | Disabled during invalid model, stale source, low storage, or resource conflict |
| Cancel | Always available while queued/running; immediate visual response |
| Use This Version | Only for fully validated and still-current result |

### 17.3 Status and error UX

- Status must distinguish Downloading Model, Waiting for Resource, Preparing,
  Transforming, Validating, Publishing, Cancelling, Completed, Failed, and
  Interrupted.
- Never report a queued job as processing.
- Error copy states the failed stage, whether source/project changed, whether
  retry is safe, and whether any result exists.
- License, consent, and revoked-model errors cannot be bypassed by Retry.
- Unsupported-device state offers compatible models, smaller scope, or exit;
  it does not imply the device is broken.
- A model/download size is shown before an external download begins.
- Local processing and the absence of upload are stated truthfully. A later
  remote provider must change this copy and require explicit selection.

### 17.4 Accessibility and localization

- English is the source locale and Korean is authored/reviewed in
  `Language/screens/voice_transformation.json`.
- No user-visible or accessibility string is hard-coded in Swift.
- VoiceOver exposes model provenance, install state, variant, selected state,
  effective parameter value/range, progress stage/value, and result validation.
- Controls meet minimum touch target and contrast requirements across every
  Taption theme.
- Dynamic Type does not clip model names, provenance, errors, or action labels;
  the panel scrolls rather than shrinking controls below policy.
- Color never carries Original/variant/status meaning alone.
- Preview switching and transformation completion provide optional nonessential
  haptics that respect system settings; no repeated progress haptic.

## 18. Privacy, security, and abuse safeguards

### 18.1 Local data protection

- Source audio, transformed audio, models, consent records, and manifests remain
  local unless the user explicitly exports them.
- Durable voice assets use project/Application Support protection appropriate to
  private media; encryption keys and sensitive consent references use Keychain.
- Logs and diagnostics never include PCM, model bytes, transcript text, person
  names, file bookmarks, or absolute paths.
- Hashes are retained for integrity/provenance. Diagnostic export may use a
  shortened hash while the project manifest keeps the full hash.
- Temporary audio is excluded from backup where appropriate and deleted after
  terminal cleanup.

### 18.2 Model/package threat model

Reject packages with:

- executable scripts, dynamic libraries, symlinks, path traversal, absolute
  paths, nested archives, excessive expansion, unknown files, or pickle code;
- size/hash mismatch, unsupported schema/operator/dtype/shape, or resource
  declaration exceeding policy;
- missing/ambiguous rights, source, subject, consent, or output-use terms;
- revoked manifest/signature or incompatible engine/device version.

Parsing occurs off the main actor with bounded allocation and a destination
root check. A model never controls output paths, localization keys, URLs,
process launch, network access, or project identifiers.

### 18.3 Identity and consent safeguards

- The feature is labeled Voice Transformation, not a promise to clone any voice.
- Real-person/character target voices require verified rights records and clear
  attribution where required.
- User enrollment remains a guided, consented, separately owned feature.
- No public figure pack, scraped voice, automatic speaker-to-celebrity match, or
  public marketplace is included.
- Export provenance can identify transformed audio when the selected output
  format/project contract supports metadata; removal of provenance must not be
  implied if the format cannot preserve it.
- Current legal and App Store review is a release gate for every engine/model
  catalog revision.

## 19. Diagnostics and observability

### 19.1 Structured events

Use stable event names and fields, without media content:

| Event | Required fields |
|---|---|
| `voice_transform_job_submitted` | job/request ID, request digest prefix, source duration/frames, engine/model IDs |
| `voice_transform_stage_changed` | job ID, old/new lifecycle, stage, progress |
| `voice_transform_chunk_completed` | job ID, chunk ordinal/count, samples, duration, engine time |
| `voice_transform_cancel_requested` | job ID, stage, latency to acknowledgement |
| `voice_transform_validation_completed` | sample counts, decode, peak, joins, pass/failure code |
| `voice_transform_publication_completed` | artifact ID, byte count, hash prefix, reconciliation state |
| `voice_transform_result_installed` | project/clip/artifact opaque IDs, alternative count, selected flag |
| `voice_transform_resource_sample` | device tier, thermal, memory, stage, queue wait |
| `voice_transform_failure` | job ID, lifecycle/stage, public code, recoverability |

### 19.2 Diagnostic package

An explicit user-created diagnostic export includes:

- app version/build, OS/device tier, feature schema versions;
- engine/model identifiers and hash prefixes, not bytes;
- normalized parameter names/values;
- job lifecycle/stage/event history;
- frame/sample counts and chunk boundaries;
- memory/thermal/timing metrics and error codes;
- storage totals, not audio content or personal paths;
- manifest with sensitive fields redacted.

Logs are bounded and rotating. Normal use must not require diagnostics to recover
or complete a project.

## 20. Failure taxonomy

Errors are typed, localized by stable code, and carry `isRetryable` plus the
failed stage. Minimum codes:

| Code | Meaning | Retry |
|---|---|---|
| `sourceMissing` | Managed source no longer exists | No; choose source |
| `sourceIdentityChanged` | Source bytes/project generation differ | No; resubmit |
| `sourceDecodeFailed` | AVFoundation cannot fully decode source | Maybe after new import |
| `invalidFrameSampleMap` | Exact mapping cannot be established | No; product defect/data issue |
| `speakerAnalysisMissing` | Speaker selection requested without evidence | No; analyze explicitly |
| `speakerAnalysisStale` | Evidence belongs to another source identity | No; re-analyze |
| `speakerSelectionEmpty` | No transformable range remains | No; change selection |
| `modelNotInstalled` | Required model is absent | After install |
| `modelIdentityChanged` | Model/index hash changed | No; reconfirm |
| `modelCorrupt` | Format/hash/inspection failed | After reinstall |
| `modelRevoked` | Catalog rights/safety revocation | No |
| `licenseBlocked` | Rights fields are incomplete/ineligible | No |
| `consentRequired` | Required consent receipt absent/revoked | No |
| `unsupportedDevice` | Engine/model cannot run on device | No on this device |
| `unsupportedParameter` | Snapshot exceeds effective capability | No; edit preset |
| `resourceBusy` | Exclusive inference resource unavailable | Yes/automatic queue |
| `thermalBlocked` | Thermal state disallows start | Yes later |
| `insufficientStorage` | Safe reserve cannot be maintained | Yes after cleanup |
| `enginePrepareFailed` | Engine/model session failed | Conditional |
| `engineUnresponsive` | Engine exceeded cancellation/deadline | Conditional |
| `engineTransformFailed` | Inference failed for a chunk | Conditional |
| `outputDurationMismatch` | Exact sample count cannot be achieved | No for same engine/model |
| `outputContainsInvalidSamples` | NaN/Inf or invalid PCM | No for same engine/model |
| `outputClips` | Quality peak check failed | Maybe with parameters |
| `outputDecodeFailed` | Staged/final output cannot fully decode | Conditional |
| `publicationConflict` | Destination/generation changed | Yes after reconciliation |
| `requestIdentityConflict` | Same request ID used for different snapshot | No; product defect/caller |
| `projectInstallConflict` | Source clip/project changed before install | No; review result |
| `cancelled` | User cancellation completed safely | User may retry |
| `interrupted` | App/system stopped active job | Yes after validation |
| `unknownInternal` | Redacted unexpected failure | Conditional; diagnostic |

## 21. Validation strategy

Evidence lanes remain separate: source/static checks, named unit tests,
simulator build/tests, simulator runtime, connected-device install/readback,
physical behavior/performance, and release state.

### 21.1 Pure policy tests

`TaptionSpeechPolicy` tests must cover:

- capability intersection and unsupported parameter rejection;
- canonical parameter encoding and request digest stability;
- request ID same/different snapshot behavior;
- frame-to-sample mapping across every supported rational FPS/rate, negative or
  overflow rejection, monotonicity, and range count;
- chunk planning for empty, one-sample, exact-target, long, silence, no-silence,
  tie, maximum, and cancellation cases;
- chunk coverage exactly once with no gaps/overlap;
- speaker range union, adjacency, unknown, overlap policy, stale identity, and
  empty mask;
- crossfade bound and no bleed outside transformed range;
- device-tier capability and thermal/resource admission;
- preview range selection and variant equality;
- cache/request key inclusion of every result-affecting field.

### 21.2 Model and catalog tests

- Valid exact manifest and catalog admission.
- Missing source/license/output rights/consent fields rejected.
- Size/hash/signature/version/engine mismatch rejected.
- Path traversal, symlink, executable, pickle, archive bomb, unknown file, tensor
  shape/dtype/operator/resource-limit attacks rejected.
- Same model/hash reuses installation; same ID/different hash requires update.
- Multiple index candidates never auto-select.
- Install cancellation leaves no final/partial entry.
- Clear/revoke racing install produces complete ready or clean absent/revoked,
  never partial.
- Model lookup racing replacement cannot delete or overwrite the new entry.
- Download/publication lock never blocks a main-actor heartbeat.
- Preset becomes `needsReconfirmation` after any engine/model/index identity
  change.

### 21.3 Job coordinator tests

- Every legal state transition and every illegal transition.
- Stage cannot publish a terminal state; exactly one terminal event.
- Monotonic progress and determinate chunk sample weighting.
- Queued cancel performs no prepare.
- Cancel at every running stage cleans staging and performs no project mutation.
- Retry eligibility and frozen-snapshot revalidation.
- Startup active-to-interrupted recovery after handlers register.
- Publication checkpoint recovery before/after final rename.
- Same request ID/digest idempotency and conflict on different digest.
- Source/model/project change before execute and before publish.
- Resource wait/cancel/priority and thermal expiration.
- Unresponsive engine deadline without main-actor block.

### 21.4 Pipeline tests with fake engine

The fake engine must support deterministic identity, delay, cancellation,
failure injection, invalid sample count, NaN output, clipping, and corrupt file.
Prove:

- short and long clip complete paths;
- one model prepare for all chunks;
- exact output samples and frame range;
- selected speaker conversion with unselected sample identity;
- original/variant preview exact source range;
- variant parameter isolation;
- full decode required before publish;
- malformed output never becomes a result;
- destination pre-existence is preserved;
- same-volume atomic publication and verified manifest;
- crash after prepared, after rename, and before project install;
- source/project remains intact after every injected failure;
- one project mutation, one undo, one redo, and save/reopen parity;
- export-copy does not mutate the project.

### 21.5 Persistence tests

- Empty legacy project decodes to empty Voice Transformation state.
- v1 round trip with multiple sources, alternatives, and selected versions.
- Unknown/corrupt version fails closed without changing other project data.
- No absolute path survives encode.
- Missing result file produces unavailable artifact state, not project failure.
- Duplicate request digest dedupes safely.
- Delete selected alternative chooses defined fallback and is undoable.
- Garbage collection never deletes an artifact referenced by project, undo, a
  pending result, or active export.

### 21.6 Media fixtures

Keep small repository-safe synthetic or consented fixtures with exact expected
metadata:

- mono/stereo, 44.1/48 kHz, silence, clean speech, background noise;
- 23.976/29.97/59.94 ownership ranges;
- short, exact chunk threshold, threshold+1 sample, multi-chunk long fixture;
- two speakers, overlap, unknown, no selected speaker;
- clipped, NaN-generating fake output, truncated container, duration mismatch;
- Korean and English speech for subjective engine validation, stored only when
  rights permit test distribution.

### 21.7 Simulator evidence

Simulator uses only fake or tiny deterministic non-AI engines. It proves UI,
state, persistence, cancellation, publication, localization, Dynamic Type,
VoiceOver labels, memory ownership, and project undo/redo. Simulator results do
not approve real model performance or audio quality.

### 21.8 Connected-device functional matrix

Run on the minimum declared iPad/iPhone and representative high-end devices:

1. Install and read back exact version/build/SHA.
2. Download/install/verify an approved model; cancel/retry install.
3. Preview Original and all supported variants with wired/Bluetooth/built-in
   routes where playback is in scope.
4. Transform short and 5/30-minute clips; background/foreground transitions.
5. Cancel early/middle/validate/publish and verify no project mutation.
6. Low-storage admission and mid-job storage pressure.
7. Memory warning and thermal serious/critical behavior.
8. Project save, force quit, reopen, alternative selection, undo/redo.
9. Selected-speaker, overlap, unknown, and stale-analysis cases.
10. Export/copy and full decode on another trusted reader.
11. Run STT/diarization/export contention cases and verify explicit queueing.
12. Repeat 30-minute cycle and preserve metrics/logs.

### 21.9 Audio-quality gate

A real engine/model pair needs both objective and reviewed listening evidence:

- exact duration/sample/frame acceptance;
- no invalid samples, clipping, missing joins, channel swap, or DC fault;
- source intelligibility and word completeness;
- speaker/target similarity measured with a separately approved evaluation
  method, never the shipping recognition centroid unless that use is designed;
- original-versus-result loudness controlled for blinded comparison;
- at least 20 representative consented Korean/English clean-speech samples and
  applicable pitch/speaker ranges;
- two independent reviewers for artifacts selected for a release candidate;
- known failure modes and unsupported input published in product/help copy.

Quality results for one model/device cannot be generalized to another hash or
device tier.

### 21.10 Release gates

- CODEMAP and FEATURE_BOUNDARIES owner registration complete.
- Exact engine source and dependency audit approved.
- Exact model/weight/subject/output rights approved.
- No AGPL/GPL/prohibited runtime or unknown model in source, bundle, archive, or
  download catalog.
- All pure/focused/full regression tests pass with named counts and xcresults.
- Release build succeeds through the repository build lock.
- Physical device install/readback and the complete functional/performance/audio
  matrix pass on declared device tiers.
- Privacy/localization/accessibility review complete.
- Release version/note/checkpoints are consistent if app code is installed.
- TestFlight/App Store upload occurs only under separate explicit approval.

## 22. Implementation plan and dependencies

Each phase is independently mergeable only after its gates pass. Do not begin a
real engine before the fake-engine architecture is durable.

### Phase 0 — Approval and ownership

**Depends on:** this document approval.

1. Assign an ACTION_ITEMS feature ID and owner priority.
2. Register exact source/test owners in CODEMAP.
3. Add the feature state/coordinator/runtime/persistence boundary to
   FEATURE_BOUNDARIES.
4. Decide MVP input contract: managed Voice Script recording, imported Voice
   Clip, or both.
5. Confirm relationship and sequencing with FEAT-025/FEAT-026.
6. Freeze public names: Voice Transformation / 음성 변환.
7. Approve the release-slice scope and non-goals.

**Exit:** architecture paths and product scope are owner-approved; no engine is
chosen.

### Phase 1 — Pure contracts and fake engine

**Depends on:** Phase 0.

1. Implement capability, parameter, manifest, snapshot, request identity,
   frame/sample map, chunk, speaker-mask, and resource policies.
2. Implement fake engine and prepared session with failure/cancellation seams.
3. Implement job lifecycle/store/coordinator without UI.
4. Implement staging validator/publisher and result manifest.
5. Implement project state/codec/store/migration and one explicit install API.
6. Add all pure, coordinator, pipeline, publication, and persistence tests.

**Exit:** deterministic input becomes a validated alternative, survives reopen,
and undo/redo works with no real AI runtime.

### Phase 2 — UI vertical slice

**Depends on:** Phase 1.

1. Add localized catalog entries and generated resources.
2. Implement feature coordinator/presentation state and thin app bridge.
3. Implement input/model selection, Original/A-B preview, parameters, progress,
   cancel/retry, result, alternatives, and errors using fake engine.
4. Add compact/iPad policies, accessibility, Dynamic Type, theme coverage, and
   UI source tripwires.
5. Run focused simulator tests and runtime walkthrough.

**Exit:** full user flow works without real inference and does not change
subtitle/source semantics.

### Phase 3 — Model lifecycle

**Depends on:** Phase 1; can overlap Phase 2 only with disjoint ownership.

1. Define signed/embedded curated catalog codec.
2. Implement safe native model package inspector.
3. Implement download/install/verify/publish/revoke/delete states.
4. Implement license, subject, consent, device, storage admission.
5. Implement model and preset stores plus race/security tests.
6. UI connects catalog state only after model core proof.

**Exit:** an approved inert test model installs and survives all integrity,
security, cancellation, clear, and update races.

### Phase 4 — Candidate engine evaluation

**Depends on:** Phase 3.

1. Audit candidate repository, commit, full transitive graph, runtime, model
   format, weights, source/subject/output rights, and App Store constraints.
2. Build a separate experimental adapter behind `VoiceTransformationEngine`.
3. Run tiny offline physical-device feasibility: prepare, one chunk, cancel,
   memory, thermal, sample exactness.
4. Reject the candidate if it requires prohibited runtime/code, executable model
   formats, remote fallback, unsafe memory, or cannot preserve exact duration.
5. Only an accepted candidate moves into production source and catalog.

**Exit:** one engine/model pair has documented license and physical-device
evidence. Failure exits without changing Phase 1-3 architecture.

### Phase 5 — Offline MVP completion

**Depends on:** accepted Phase 4 engine.

1. Integrate engine with short/full transformation.
2. Enable device-tier A-D previews and capability controls.
3. Tune chunking, resampling, alignment, crossfade, loudness, and cache from
   measured evidence.
4. Complete device, audio-quality, storage, memory, thermal, interruption,
   localization, accessibility, and regression gates.
5. Prepare release metadata and device handoff only under explicit approval.

**Exit:** MVP definition of done in section 24 is complete.

### Phase 6 — Selected speaker and project batch

**Depends on:** Phase 5 and compatible stored diarization.

1. Add speaker selection/overlap UI and mask pipeline.
2. Prove unchanged source samples outside selected ranges.
3. Add selected project segment queue, per-item results, cancel, retry, and
   failure isolation.
4. Do not add folder watching or app-wide task infrastructure.

**Exit:** selected speaker and project batch pass exactness and device gates.

### Phase 7 — Audio lane/export integration

**Depends on:** FEAT-026/multi-audio-lane contract and Phase 5.

1. Add transformed artifact source kind to the canonical Voice Clip/audio-lane
   schema.
2. Add Original/Narration/AI selection without replacing source media.
3. Extend export with explicit selected track/mixture semantics and manifest.
4. Prove full decode, source stream preservation, duration, and reopen/export
   parity.

**Exit:** named transformed lane behavior is product-defined and validated.

### Phase 8 — Record-then-transform audition

**Depends on:** Phase 5.

1. Add microphone permission and route owner integration.
2. Record a bounded utterance, wait for explicit/validated silence, transform as
   an ordinary local job, and play the complete result.
3. Handle calls, route changes, Bluetooth, interruptions, echo/feedback, and
   cancellation.

**Exit:** physical route matrix passes. This phase does not authorize continuous
real-time conversion.

### Phase 9 — Continuous live audition research

**Depends on:** Phase 8 plus separate owner approval.

Research only: bounded audio ring buffers, existing VAD/input gate, prepared
session residency, stitching, underrun recovery, route change, app lifecycle,
thermal, and latency tiers. It needs a new feature boundary and must not share
the offline coordinator state machine. Ship only if sustained physical latency,
quality, feedback safety, and thermal gates pass.

## 23. Review checklist for every pull request

- [ ] Changed paths match the approved phase allowlist and CODEMAP owners.
- [ ] No upstream VoxWeave code or prohibited dependency was copied/imported.
- [ ] No UI, source, timing, project, model, or export behavior outside the
      approved slice changed.
- [ ] State/coordinator/runtime/persistence owners remain separate.
- [ ] ContentViewModel bridge is composition/result application only.
- [ ] User-visible strings use localization catalog and authored Korean.
- [ ] Every user mutation publishes current visible state synchronously and
      commits/undoes/saves once.
- [ ] Source/model/request identity is frozen and revalidated.
- [ ] Cancellation and every failure leave source/project intact.
- [ ] No main-actor blocking file/model work or coarse lock contention.
- [ ] Byte/count cache budgets and concurrent store/lookup/clear tests exist.
- [ ] Exact frame/sample, manifest, full decode, and atomic publication proofs
      exist.
- [ ] Named tests and evidence lanes are reported without inflating simulator
      evidence into physical proof.
- [ ] Device-only gates remain open until observed on declared devices.
- [ ] Rollback is removal of the new alternative/feature path, not destructive
      project migration.

## 24. MVP definition of done

MVP is complete only when all statements are true:

1. CODEMAP/feature boundary/action item define the approved owners and scope.
2. One separately audited native local engine/model pair is admitted.
3. Original plus capability-appropriate synchronized previews work from the
   exact same frame/sample range.
4. Full short and long transformation produces an exact-duration validated
   Voice Clip alternative without changing subtitle/source data.
5. Source/model/engine/parameter identities and complete provenance are stored.
6. Full decode, quality checks, manifest, atomic publication, crash
   reconciliation, and explicit project installation are proven.
7. Cancel/retry/interruption/source-change/model-change/low-storage/thermal and
   memory-pressure cases fail safely.
8. Save as Alternative, Use This Version, discard, export copy, undo, redo, and
   reopen are deterministic.
9. Preview and intermediate cache is bounded and concurrent-race safe; project
   assets are never treated as cache.
10. No prohibited source/runtime/model exists in the app or downloadable
    catalog, and all rights/consent gates pass.
11. English/Korean, Dynamic Type, VoiceOver, touch targets, and all Taption
    themes pass.
12. Focused/full tests, release build, device install/readback, physical
    behavior, performance, and reviewed audio-quality evidence pass separately.
13. All known limits are documented and no real-time, selected-speaker,
    multi-lane, training, separation, or marketplace behavior is implied unless
    its later phase independently completed.

## 25. Open owner decisions

These do not block Phase 0 documentation, but each blocks the named later work:

1. Which managed Voice Clip source is MVP-first: Voice Script recording,
   imported clip, or both?
2. Does Taption create a general canonical `VoiceClipArtifact` before this
   feature, or use a narrowly typed transformation artifact with an adapter?
3. Which minimum iPad/iPhone and OS are allowed for a candidate engine?
4. Is model download permitted in the paid build, or must v1 ship a curated
   built-in model only?
5. Are user-supplied safe-format models ever a public feature? Default is no.
6. What exact rights/consent review owner signs model catalog records?
7. Which candidate engine/runtime is worth a separate evaluation? No candidate
   is approved by this document.
8. Is selected-speaker conversion part of first release or Phase 6?
9. Which project/audio-lane milestone unlocks transformed-track video export?
10. Should pending validated results persist across relaunch, and for how long?
    Proposed: project-scoped, maximum 3 results or 7 days, explicit cleanup.
11. Should generated-audio provenance be embedded in export metadata when the
    format permits? Proposed: yes, with truthful format limitations.
12. Is continuous live audition strategically required? Default is research
    only after offline and record-then-transform proof.

Until answered, conservative defaults in this document apply.

## 26. Upstream-to-Taption traceability

This table lets a future reviewer reproduce why an idea exists without using
upstream code as an implementation dependency.

| Taption requirement | Upstream evidence reviewed | Independent Taption owner |
|---|---|---|
| Local offline media and preview | README offline workflow | Feature coordinator/pipeline |
| Four synchronized variants | README/media UI and protocol | Preview policy/UI |
| Selected speaker and overlap | Media analysis/conversion sources | Speaker-mask policy |
| Long low-energy chunks and one model session | Architecture/media chunk sources/tests | Chunk policy/prepared session |
| Exact sample alignment/fades | Media processing and tests | Frame/sample map and pipeline |
| Immutable source/model snapshot | Execution snapshot tests/task sources | Job snapshot/request identity |
| Hash/provenance model registry | Model schema/registry/import tests | Model manifest/store |
| Durable cancel/retry/recovery | Task manager/repository/protocol tests | Job coordinator/store |
| Full-decode result manifest | Conversion result schema/media publication | Validator/result manifest |
| Atomic publication checkpoint | Media checkpoint/publication tests | Artifact publisher |
| Resource exclusion | Offline/realtime architecture | Resource scheduler |
| Diagnostic redaction | Diagnostics/logging docs/tests | Feature diagnostics |
| Rights-aware model catalog | Model policy/catalog schema | Catalog/consent admission |

## 27. Primary references

All upstream links are pinned to the audited revision where possible.

- [VoxWeave repository](https://github.com/CheshireMew/VoxWeave)
- [Audited revision](https://github.com/CheshireMew/VoxWeave/tree/66292912ef11ce66b5941878ea4b988ca1028820)
- [README](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/README.en.md)
- [Architecture](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/docs/ARCHITECTURE.md)
- [Protocol](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/docs/PROTOCOL.md)
- [Validation record](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/docs/VALIDATION.md)
- [VoxWeave AGPL-3.0-only license](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/LICENSE)
- [Third-party notices](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/THIRD_PARTY_NOTICES.md)
- [Model source and rights policy](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/MODEL_POLICY.md)
- [RVC model schema](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/schemas/voxweave-rvc-model.v1.schema.json)
- [Model catalog schema](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/schemas/catalog.v1.schema.json)
- [Conversion result schema](https://github.com/CheshireMew/VoxWeave/blob/66292912ef11ce66b5941878ea4b988ca1028820/schemas/voxweave-conversion-result.v1.schema.json)
- [RVC reference repository at the upstream-pinned revision](https://github.com/RVC-Project/Retrieval-based-Voice-Conversion-WebUI/tree/4338f12c3c28c80b3ac015e2d0df66c41592746d)

Taption repository contracts that remain authoritative during implementation:

- `AGENTS.md`
- `docs/product_behavior/PRODUCT_DEFINITION.md`
- `docs/project_reference/CODEMAP.md`
- `docs/project_reference/FEATURE_BOUNDARIES.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `.agents/skills/taption-speech-ai/SKILL.md`
- `.agents/skills/taption-validate-change/SKILL.md`
- `.agents/skills/taption-localize-ui/SKILL.md`
- `.agents/skills/taption-release-version/SKILL.md`
- `.agents/skills/taption-device-handoff/SKILL.md`

## 28. Final implementation rule

If an implementation choice conflicts with this document, Taption's current
product definition, CODEMAP, feature boundary, repository skills, or exact
frame/project contracts, the live Taption contract wins. Update this proposal
through owner review before widening scope. Never use an upstream behavior or
implementation detail as authority to weaken source preservation, timing
exactness, user consent, licensing, device proof, or project integrity.

---

# Taption Agentic Editing and Declarative Edit Plan

> A clean-room product and engineering specification derived from an audited
> Diffusion Studio editor/DAPI source snapshot. This part defines how Taption
> can let an AI or external coding agent understand a project, propose a
> frame-exact edit and hand the result back as ordinary editable Taption data.

Document status: implementation-ready proposal; no runtime or dependency is
approved by this document. Research cutoff: 2026-08-13. The source revisions,
license boundaries, adopted ideas, rejected mechanisms, schema, state
ownership, security limits, validation plan and rollout gates below are part
of the proposal.

## 29. Executive decision

Taption should adopt the **agent workflow and typed document-control ideas**
demonstrated by Diffusion Studio, but it must not embed Diffusion Studio,
execute its TSX, install the historical DAPI SDK or make an MPL-licensed web
engine part of the iOS app.

The recommended Taption feature is:

**Agentic Editing** — an optional local-first automation layer that converts a
natural-language brief into a versioned `Taption Edit Plan`, shows an exact
before/after preview, and applies only user-approved operations through
Taption's existing canonical edit owners. The accepted result is an ordinary
editable Taption project. There is no hidden agent timeline and no code that
continues running after the edit.

The first useful release is narrower than Diffusion Studio:

1. inspect the open Taption project and its selected media;
2. reuse bounded waveform, cut, transcript and representative-frame evidence;
3. create a typed, frame-native edit proposal;
4. validate it against the exact project generation;
5. show operation, timing and visual diffs;
6. apply selected sections as one canonical undoable transaction;
7. leave subtitles, clips, markers, chapters and styles manually editable;
8. never export, upload media, fetch a URL or delete source files implicitly.

This creates most of the value in the screenshot — “give the agent the raw
footage and ask it to cut the video” — without weakening Taption's local-first,
single-video-track, subtitle-focused product contract.

### 29.1 Product thesis

The differentiator is not “video represented as arbitrary code.” It is:

- the agent receives enough **structured context** to reason about real media;
- the agent can express edits through a **small, inspectable command model**;
- every proposed mutation remains **frame exact and reversible**;
- every result is verified against both the **document structure** and sampled
  **viewer output**;
- a person resumes work in the same editor with no format conversion.

### 29.2 Adoption boundary

| Decision | Outcome |
|---|---|
| Typed project context | Adopt |
| Bounded media inspection tools | Adopt and adapt |
| Brief-first, A-roll-first staged workflow | Adopt |
| Declarative, stable-identity edit intent | Adopt as a data plan |
| One atomic undoable commit | Adopt |
| Representative-frame capture verification | Adopt |
| Human editability after automation | Adopt |
| Arbitrary TSX/Solid/npm execution | Reject |
| Embedded Electron/web editor | Reject |
| Historical `@diffusionstudio/dapi` package | Reject |
| Unbounded base64 image payloads | Reject |
| Raw local paths in plans | Reject |
| Implicit remote upload or URL fetch | Reject |
| Live reactive agent code persisted in projects | Reject |
| Infinite-canvas/motion-graphics expansion in MVP | Reject |

## 30. What the screenshot actually identifies

The screenshot describes an official 2026 Diffusion Studio release made of
several related repositories, not one package that can safely be copied into
Taption.

| Upstream surface | Audited revision | Role | License signal |
|---|---|---|---|
| `diffusionstudio/editor` | `1f491b03c8193f99efc945d1e5bb16a74c13ba38` | Current editor, desktop shell, bundled `dapi` CLI, JSX runtime and command router | MPL-2.0; desktop brand assets excluded |
| `diffusionstudio/skills` | `5e005681ac3992a79452c59b03873849c1ecbbb3` | Agent instructions, media-analysis workflow, examples and editing guidance | MIT |
| `diffusionstudio/launch-video` | `b96492eccbc66685880dfc2c9afbea7bdb5f8ca9` | Real launch video authored as a Solid JSX composition | MIT |
| `diffusionstudio/agent` | `c45f9dee4c9e4eb9209efa6b8b544ca790632100` | Older experimental Python/browser agent | MIT; stale relative to current editor |
| `diffusionstudio/core` | `4e784a7136b3b08e7b9b0c69504085897bf18647` | Older browser compositor and NLE concepts | MPL-2.0 plus separate product/commercial statements |

The audited editor reports version `0.132.0`. Its repository describes an
agent writing a SolidJS TSX composition, compiling it through `dapi mount` and
materializing every element as an editable entity. The current CLI lives in
that editor repository. The npm package named `@diffusionstudio/dapi` is an
older 1.0.1 client SDK last published in 2025 and is not the current bundled
CLI architecture shown by the screenshot.

### 30.1 Audited source coverage

The research included:

- all current CLI command groups and wire types;
- CLI validation, compilation and app-connection code;
- editor-side routers for project, asset, media, selection and node operations;
- mount, stable-root reconciliation and live-mount lifecycle;
- transaction, rollback, undo, redo and persistence hooks;
- media probe, representative-frame triage, filmstrip, waveform, transcript
  and multimodal-listen implementations;
- JSX timing, sequence, caption, audio-sync, generation and error contracts;
- the official editor and watch skills;
- talking-head and podcast edit examples;
- the complete launch-video entry point and scene/timing layout;
- the older agent's raw-code tool, visual-feedback loop and documentation
  search;
- the older core engine's composition, layer, clip, transition, effects,
  keyframe and checkpoint concepts;
- repository licenses, package metadata, release workflows and visible test
  surfaces.

The audited `editor` snapshot contained 820 tracked files. No conventional
tracked `*.test.*`, `*.spec.*`, `test/` or `tests/` paths were found. Its root
quality scripts run TypeScript checking and linting, while release automation
builds, signs and notarizes the macOS app. This is an upstream evidence gap:
Taption must not infer production safety from the demo or repository activity.

## 31. License, provenance and clean-room firewall

This proposal is a source study, not approval to incorporate upstream code.

### 31.1 Rules

1. Do not add `diffusionstudio/editor`, `diffusionstudio/core`, the Electron
   app, the JSX runtime or their transitive packages to Taption.
2. Do not copy MPL source files, internal algorithms or type definitions into
   Taption without a separate owner and legal review.
3. Do not use Diffusion Studio names, logo, screenshots, desktop brand assets,
   prompt examples, demo footage or launch-video artwork in the shipping app.
4. The MIT skills and launch-video source may inform concepts, but copied
   material would still require notices. This document paraphrases behavior and
   proposes an independent native design.
5. Treat the historical MIT DAPI npm package as obsolete evidence, not as a
   candidate dependency.
6. Diffusion Studio Core's repository license and separate watermark or
   commercial-product statements require reconciliation before any evaluation.
   The default decision remains no dependency.
7. Provider, model, transcript, voice, fetched-media and generated-asset terms
   are separate from source-code licenses.
8. Every future third-party candidate must pass Taption's GPL/AGPL prohibition,
   attribution, privacy, binary-size, offline, device, architecture and export
   review before code is added.

### 31.2 Clean-room implementation record

Before implementation begins:

- retain these pinned upstream links as provenance;
- register the feature owner and focused tests in `CODEMAP.md`;
- create Taption-native names, schemas and Swift protocols;
- keep upstream clones outside the shipping source tree;
- record any copied MIT text or fixture explicitly in third-party notices;
- require a changed-path and license audit in every dependency-related PR.

## 32. Current Taption baseline

Taption already has most of the difficult media and timeline foundations that
the upstream agent needs:

- `NLEProjectGraphSnapshot` exposes a UI-independent graph of project, media,
  tracks, clips, trims, caption spans, cut boundaries, seams, gaps and speech
  artifacts with stable identifiers;
- project mapping retains primary FPS, frame duration, total frames, source
  frames and timeline frames;
- `NLEMulticlipTimelinePlanner` owns pure clip movement, split, delete, trim,
  join, overwrite and gap calculations;
- source subtitle projection preserves canonical source captions and user
  revision overlays through clip edits;
- subtitle mutations have explicit revision and stale-result checks;
- clip/subtitle changes participate in the existing undo and autosave path;
- waveform, VAD, cut analysis, Auto Caption, speaker attribution and project
  persistence already have domain owners;
- global-canvas and timeline snapshots can support bounded structural preview;
- export remains a separate explicit user action.

Agentic Editing must therefore be an **adapter over current owners**, not a
second NLE engine.

### 32.1 Gaps the new feature must fill

- immutable, redacted project context designed for an agent;
- versioned plan schema with stable operation semantics;
- pure whole-plan preflight and dependency validation;
- plan-versus-current-project conflict detection;
- before/after timeline and sampled-frame preview;
- partial-accept dependency resolution;
- one batch transaction across selected existing edit owners;
- provider consent, prompt-injection defense and data-minimization policy;
- plan receipt and optional external plan import/export;
- agent-specific diagnostics, cancellation and resource limits.

### 32.2 Existing owners that must remain authoritative

| Meaning | Current Taption owner |
|---|---|
| Media import/open | `ContentViewModel+Media*.swift`, `+Import.swift`, loaded-media session |
| Project open/save | project adapters and `Core/Common/Project/` |
| Frame/index truth | `TaptionCoreEngine/Frame` and matching app adapters |
| Timeline rendering | `TimelineViewportCanvas`, track host and scene presentation |
| Clip calculations | `NLEMulticlipTimelinePlanner` and NLE edit owners |
| Subtitle edits | subtitle policy/store/projection and edit-history owners |
| Cut evidence | Taption Cut Analysis package and app adapter |
| Speech/VAD/transcript | speech policy/runtime and recognition owners |
| Project format | FCPXML/AISS project stores and sidecars |
| Export | existing export renderers and user-triggered export UI |

Agentic Editing may read immutable packets from these owners and submit an
explicit validated result. It may not own their canonical state.

## 33. Complete upstream applicability inventory

The following inventory prevents implementers from repeatedly rediscovering
the upstream surface or accidentally treating a rejected mechanism as approved.

### 33.1 App and document commands

| Upstream item | Taption decision | Taption form |
|---|---|---|
| `open app` | Not applicable on iOS | Existing app lifecycle |
| `open file` | Adopt concept | Existing Files/Photos import, no raw agent path |
| `open folder` recursively | Adapt | User-selected folder/context package, bounded supported media scan |
| Folder-to-project marker file | Reject for media folders | Project identity stays in managed Taption project data |
| `context` | Adopt | Redacted `AgentProjectSnapshot` |
| `mount` composition | Replace | Validate and preview `TaptionEditPlan` |
| Headless editor | Defer | External plan exchange first; no headless mobile mutation |
| Screenshot | Adapt | Bounded app/panel diagnostic only with user action |
| Logs | Adopt | Redacted structured agent job events |
| Bug report via GitHub | Reject in app | Existing Help/diagnostic handoff, no implicit external issue |
| `whoami` | Replace | Local provider/account status; not part of project truth |

### 33.2 Project, asset, folder and selection commands

| Upstream item | Decision | Contract |
|---|---|---|
| Project active/list/set | Adopt read-only concept | Current open project ID and explicit user project selection |
| Project create | Existing workflow | Never performed implicitly by an edit plan |
| Project delete | Reject | Agent cannot delete projects |
| Asset add | Adapt | User-authorized import intent; plan references only admitted asset IDs |
| Asset list/tree | Adopt | Read-only media inventory with stable IDs and safe metadata |
| Asset move/folder organization | Defer | Separate explicit library feature, not an edit side effect |
| Asset delete | Reject in MVP | No source or project-asset deletion |
| Asset export | Existing explicit action | Never agent-triggered automatically |
| Folder create/rename/move/delete | Reject in MVP | Outside current edit scope |
| Selection list | Adopt | Selected clips/subtitles/range in snapshot |
| Selection set/focus | Adapt | Preview-only navigation; no canonical document mutation |

### 33.3 Media understanding commands

| Upstream item | Decision | Taption implementation direction |
|---|---|---|
| Probe container/tracks | Adopt | Existing AVFoundation/codec inspection packet |
| Explicit frame grab | Adopt | Source-frame request with hard count/pixel limits |
| Even frame sampling | Adopt | Hierarchical overview only |
| Automatic informative frames | Adopt concept, reimplement | Use cut evidence plus settled-frame/novelty policy |
| Contact sheets | Adopt | Maximum 12 cells, timecode and source ID labels |
| Filmstrip | Adopt | Existing preview/cache owners; not exact-cut evidence |
| Waveform | Adopt | Existing waveform surface and speech/silence ranges |
| Word-level transcription | Adopt | Existing Auto Caption decoder words when available |
| Prompt-guided media listen | Optional/deferred | Explicit remote consent; audio-only by default when sufficient |
| Local audio/video windowing | Adopt | Exact source-frame range, not floating seconds |
| Transcription fingerprint cache | Adopt concept | Derived-analysis fingerprint; never overwrite edited subtitles |
| Audio cross-correlation sync | Defer | Separate multi-recorder feature approval |

### 33.4 Document and node commands

| Upstream item | Decision | Taption form |
|---|---|---|
| Node list | Adopt | Project graph node summaries |
| Node tree | Adopt | Bounded clip/subtitle/marker/chapter hierarchy |
| Node grep | Adapt | Typed filters; avoid unrestricted regex denial of service |
| Node capture | Adopt | Before/after sampled viewer frames |
| Node insert | Replace | Typed insert operation |
| Node patch | Replace | Typed operation-specific mutation |
| Node duplicate | Adapt | Clip/subtitle duplication only when existing owner supports it |
| Node remove | Adapt | Explicit item/range removal with review |
| Node render | Existing export | Not part of agent apply |
| Stable root identity | Adopt | Stable project/track/clip/subtitle IDs and upsert preconditions |
| Omission deletes owned roots | Reject | Absence in a plan never means deletion |
| Live reactive mounted graph | Reject | Accepted plan becomes canonical static project state |

### 33.5 Composition and timeline concepts

| Upstream concept | Decision | Rationale |
|---|---|---|
| Explicit sequence groups | Adopt | A-roll, B-roll/audio/caption groups make plans reviewable |
| Non-overlap invariant | Adopt through current planners | Existing clip overwrite/gap rules remain authority |
| Explicit start/end/source-in/source-out | Adopt with frame-native fields | Core edit vocabulary |
| Seconds and implicit 30 FPS | Reject | Violates source-FPS/frame truth |
| Scene graph | Adapt narrowly | Use project graph, not a second spatial editor |
| Infinite canvas | Reject for this feature | Taption remains subtitle-focused single-video-track NLE |
| Layering | Partially applicable | Captions/markers/evidence only; no new video-layer product scope |
| Transitions | Defer | Separate product/renderer feature |
| Keyframes/animation | Defer | Separate motion feature |
| Effects/masks/HTML/WebGPU shaders | Reject for MVP | Large scope, unsafe code and no current owner |
| Rich native text | Existing subtitle style | Agent may select a validated preset, not invent raw UI values |
| Generated image/video/audio assets | Defer | Separate provider/rights/job owner required |
| Generated speech/voices | Defer to speech/voice feature | Must not bypass voice consent or model catalog |
| Deterministic structure | Adopt | Persist accepted outputs; never rerun a model to reopen a project |
| Declarative dependency graph | Adopt for analysis jobs | Bounded typed tasks with cache keys and cancellation |

### 33.6 Agent workflow practices

| Practice | Decision | Taption rule |
|---|---|---|
| Probe first | Adopt | Do not transcribe/decode unsupported media blindly |
| Waveform + filmstrip overview | Adopt | Cheap structural pass before expensive analysis |
| Targeted listen/transcribe | Adopt | Match analysis depth to the request |
| Brief first | Adopt | User request becomes immutable job brief |
| A-roll first | Adopt | Validate story spine before secondary changes |
| Layer secondary assets later | Adapt | Styles, captions, chapters and markers follow the primary cut |
| Default visual budget zero | Adopt | Do not add decorative text/effects without request |
| Capture after meaningful stages | Adopt | Structural success is not visual proof |
| Reconcile capture with brief | Adopt | Each plan section carries evidence and acceptance criteria |
| Do not render just to verify | Adopt | Use bounded capture; export remains user-triggered |
| Auto captions last | Adapt | Transform existing captions exactly; rerun STT only by consent |
| No target duration means no editorial cuts | Adopt conservatively | Offer analysis/proposal, do not invent a shorter story |
| Verify first frame of every cut | Adopt with cap/hierarchy | Detect motion blur and incorrect source-in |
| Keep meaningful pauses inside clips | Adopt | Do not turn retained speech pauses into blank timeline gaps |

### 33.7 Older agent and core ideas

The older `diffusionstudio/agent` confirms three useful concepts:

- separate edit execution from visual feedback;
- retrieve domain guidance instead of stuffing all documentation in every
  prompt;
- do not render until the requested composition passes review.

Its implementation is not a candidate. It sends arbitrary JavaScript to a
browser page, keeps implicit mutable state between calls, uses remote base64
frame batches, has weak asset handling and lists async/audio/MCP/video
understanding as unfinished work.

The older `core` confirms that composition/layer/clip vocabulary, split, trim,
silence removal, captions, transitions, keyframes, masks, checkpoints,
interactive playback and final rendering can coexist in one engine. Taption
already has native owners for its approved subset. Replacing those owners with
a browser compositor would add licensing and platform risk without solving the
agent-control problem.

## 34. Product definition

### 34.1 User promise

“Describe the edit you want. Taption analyzes only the evidence needed, shows
exactly what would change, and applies the approved edit without flattening or
hiding your project.”

### 34.2 Supported first-release intents

1. Remove explicit silence ranges while preserving requested pauses.
2. Remove user-identified retakes, mistakes or filler spans.
3. Build a chronological A-roll from selected clips.
4. Produce a target-duration excerpt from a user-specified topic or range.
5. Find candidate highlights and place non-mutating markers.
6. Align existing subtitles to approved clip changes through current project
   projection rules.
7. Clean subtitle text under explicit constraints without changing timing.
8. Add chapters or markers from a reviewed outline.
9. Apply an existing subtitle style preset to a reviewed scope.
10. Answer read-only questions about speech, scenes and timestamps.

### 34.3 Explicitly unsupported in MVP

- generating or importing unrequested media;
- multiple video layers, compositing or motion graphics;
- automatic music selection or copyright decisions;
- arbitrary effects, transitions, masks, shaders or HTML;
- multi-camera/audio-recorder synchronization;
- voice cloning or transformation;
- unreviewed Auto Caption reruns;
- source media deletion or replacement;
- project creation/deletion;
- background export or upload;
- unattended batch processing of multiple projects;
- an internet-accessible control server;
- arbitrary shell, JavaScript, Python, TSX or package execution.

### 34.4 Success measures

- 100% of accepted mutations are represented by typed operations.
- 100% of operations use integer source/timeline frames and an explicit rational
  frame-rate identity.
- 0 partial document mutations after validation, conflict, cancel or apply
  failure.
- 1 existing undo entry per accepted plan section.
- 0 source files modified or deleted.
- 0 network transfer without a per-job explicit consent packet.
- 100% of visual proposals include bounded evidence at affected cuts.
- Reopen and export reproduce the accepted canonical result without rerunning
  the agent.

## 35. Release slices

### Slice A — Read-only project intelligence

- project context snapshot;
- media inventory, probe, waveform, cut and transcript evidence;
- representative frames and contact sheets;
- read-only natural-language questions with timestamped answers;
- no plan application.

### Slice B — Deterministic plan import and preview

- `.taptionedit` schema;
- strict decoder and limits;
- pure preflight;
- timeline ghost preview and operation list;
- user can inspect but not yet apply.

### Slice C — Safe clip-edit application

- split, trim, remove range, move/join and marker operations;
- one transaction;
- one undo/redo;
- stale-project rejection;
- subtitle projection through existing owners.

### Slice D — Subtitle, chapter and style operations

- text-only correction;
- chapter/marker proposals;
- existing style preset application;
- explicit dependencies and partial acceptance.

### Slice E — In-app planner

- provider-neutral planner protocol;
- optional on-device provider first if quality is sufficient;
- explicit remote-provider lane with data minimization;
- stage-by-stage progress, cancel and retry.

### Slice F — External coding-agent exchange

- export a redacted `.taptioncontext` package;
- import a `.taptionedit` plan;
- optional signed/local pairing protocol only after a separate security review;
- no remote mutation endpoint in this slice.

### Slice G — Advanced ideas requiring separate approval

- semantic multimodal video understanding;
- multi-recorder audio sync;
- generated assets;
- multi-layer compositing;
- transitions/effects/keyframes;
- authenticated local companion/MCP control.

## 36. Primary user workflows

### 36.1 “Edit this footage”

1. User opens or imports a project normally.
2. User selects the entire timeline or an exact range.
3. User opens Agentic Editing and enters a brief.
4. Taption shows what data will be analyzed and whether any data would leave
   the device.
5. The coordinator freezes an immutable project generation.
6. It probes sources and performs the cheapest evidence pass.
7. The planner returns a sectioned plan, never direct mutations.
8. Taption validates every operation and builds an after-snapshot off-main.
9. UI shows story summary, operation list, timing impact and sampled
   before/after captures.
10. User accepts all, accepts valid sections or cancels.
11. Selected sections apply once through canonical owners.
12. The user can undo, continue editing, save or explicitly export.

### 36.2 “Remove silence and retakes”

- User must specify whether natural pauses, breaths and laughter stay.
- Waveform silence is evidence, not permission to delete.
- Transcript gaps are not automatically silence.
- Each removal includes the acoustic range, surrounding words and proposed
  handles.
- Boundary choice uses current VAD/cut/subtitle policies; agent-generated
  floating-point times are not accepted.
- Plan preview plays or captures both sides of each proposed cut.

### 36.3 “Find the best 30-second clip”

- The user supplies target length and optional topic/speaker.
- The analysis pass finds semantically coherent candidate windows.
- A candidate must contain its own hook/context/payoff or explicitly report why
  it cannot.
- Exact in/out frames are chosen using decoder words, waveform and visual cut
  evidence.
- Candidate plans remain markers until the user chooses one.
- Creating a new excerpt project is a separate explicit action.

### 36.4 Read-only media question

- Duration/codec questions stop at probe.
- Pace/quiet-section questions use waveform and filmstrip.
- “What was said” uses the existing transcript.
- Open-ended visual questions use transcript plus bounded representative frames.
- Answers cite project item IDs and exact ranges.
- No project mutation occurs.

### 36.5 External coding agent

1. User explicitly exports a `Taption Context Package`.
2. Default package contains no original media.
3. Package includes schema, project fingerprint, approved metadata, transcript,
   waveform summary and bounded thumbnails chosen by the user.
4. External agent writes a `Taption Edit Plan` against that fingerprint.
5. Taption imports the file through Files, enforces size/schema/security limits
   and never trusts embedded display text as commands.
6. Taption locally recreates the preview from canonical media.
7. User review and apply are identical to an in-app plan.

### 36.6 Project changes during planning

- Any canonical clip/subtitle/marker/style generation change marks the plan
  stale.
- Read-only selection or playhead movement does not necessarily invalidate the
  plan unless the brief is selection-relative.
- A stale plan is never auto-rebased.
- User may request a fresh plan from the new generation.
- Pure revalidation may retain unchanged evidence by content fingerprint.

## 37. Proposed ownership boundary

These are candidate owners. Do not create the paths until the feature is
approved and `CODEMAP.md` registers them.

| Responsibility | Candidate owner |
|---|---|
| UI state, review selection, progress and navigation | `UI/Release/Features/AgenticEditing/` |
| Coordinator/job lifecycle | `AgenticEditingCoordinator` in the feature boundary |
| UI-free plan schema, validation, dependency and frame policy | new `TaptionAgentEditingPolicy` package |
| Read-only project snapshot adapter | `Core/Common/Project/AgentProjectSnapshotAdapter.swift` |
| Media evidence orchestration | `Core/Release/AgenticEditing/AgentMediaEvidencePipeline.swift` |
| Provider-neutral planner runtime | `Core/Release/AgenticEditing/AgentEditPlannerRuntime.swift` |
| Project plan/receipt codec | closest `Core/Common/Project/` owner |
| Canonical mutation bridge | narrow `ContentViewModel+AgenticEditing.swift` |
| Diagnostics | existing diagnostics logger through a redacted feature adapter |
| Focused tests | package tests plus feature, project, edit, export and device lanes |

### 37.1 ContentViewModel boundary

The bridge may:

- request current immutable snapshots;
- construct the feature owner with existing dependencies;
- route user intents;
- present immutable feature state;
- hand a validated transaction to existing edit owners;
- publish the committed project result.

It may not own:

- prompts or provider sessions;
- job queues, cancellation or retry;
- evidence caches;
- plan schema or validation;
- conflict resolution;
- project codec/migration;
- frame calculations;
- canonical clip/subtitle/marker/style state.

### 37.2 No parallel document

`AgentProjectSnapshot`, `TaptionEditPlan` and preview state are immutable,
derived packets. The only mutable document remains the current Taption project.
Preview never becomes an alternate autosaved project, and rejected plans never
alter project data.

## 38. Architecture

```text
User brief
  |
  v
AgenticEditingCoordinator
  |-- ProjectSnapshotAdapter ----> canonical project owners
  |-- MediaEvidencePipeline -----> waveform/cut/speech/frame owners
  |-- PlannerRuntime ------------> on-device or explicitly approved remote provider
  |-- PlanValidator -------------> UI-free policy package
  |-- PreviewBuilder ------------> immutable before/after packets
  |
  v
Review UI
  |
  | explicit accept
  v
AgentEditTransactionCoordinator
  |
  +--> existing clip/subtitle/marker/style command owners
  |
  v
one undo entry + one visible publication + autosave
```

### 38.1 Separation of concerns

- **Evidence** describes what exists.
- **Brief** describes what the user wants.
- **Plan** describes proposed operations.
- **Preview** predicts the validated result.
- **Transaction** applies approved operations.
- **Receipt** records what actually committed.

No layer may use an LLM response as canonical project data before schema,
precondition and domain validation.

### 38.2 Planner provider protocol

```swift
protocol AgentEditPlanningProvider: Sendable {
    var descriptor: AgentPlannerDescriptor { get }

    func makePlan(
        request: AgentPlanningRequest,
        evidence: AgentEvidenceBundle,
        progress: @Sendable (AgentPlanningProgress) -> Void
    ) async throws -> AgentEditPlanDraft
}
```

The protocol returns a draft only. Provider output does not contain file-system
authority, mutable object references or executable code.

### 38.3 Runtime states

```text
idle
  -> snapshotting
  -> analyzing
  -> planning
  -> validating
  -> awaitingReview
  -> previewing
  -> applying
  -> completed

Any active stage -> canceling -> canceled
Any active stage -> failed
snapshot/planning/validation/review -> stale
```

Each transition carries `jobID`, `projectID`, `projectGeneration` and
`requestGeneration`. Late callbacks with a different generation are discarded.

## 39. Core data model

### 39.1 Exact frame types

```swift
struct AgentFrameRate: Codable, Equatable, Hashable, Sendable {
    let numerator: Int64
    let denominator: Int64
}

struct AgentFrameRange: Codable, Equatable, Hashable, Sendable {
    let start: Int64
    let endExclusive: Int64
}

struct AgentSourceFrameRange: Codable, Equatable, Hashable, Sendable {
    let sourceID: String
    let rate: AgentFrameRate
    let start: Int64
    let endExclusive: Int64
}
```

All ranges are half-open. `start >= 0` and `endExclusive > start`. Integer
overflow, invalid rates, cross-source ranges and ranges outside admitted media
fail decoding or preflight.

### 39.2 Project snapshot

```swift
struct AgentProjectSnapshot: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let projectID: String
    let projectGeneration: Int64
    let projectFingerprint: String
    let primaryFrameRate: AgentFrameRate
    let totalTimelineFrames: Int64
    let media: [AgentMediaSnapshot]
    let clips: [AgentClipSnapshot]
    let subtitles: [AgentSubtitleSnapshot]
    let markers: [AgentMarkerSnapshot]
    let chapters: [AgentChapterSnapshot]
    let selection: AgentSelectionSnapshot?
    let playheadFrame: Int64
    let capabilities: AgentEditCapabilities
}
```

The snapshot contains safe IDs and digests, not security-scoped URLs, Photos
identifiers, full local paths, provider tokens, bookmarks or raw project files.

### 39.3 Brief

```swift
struct AgentEditBrief: Codable, Equatable, Sendable {
    let requestID: UUID
    let userText: String
    let localeIdentifier: String
    let target: AgentEditTarget
    let targetDurationFrames: Int64?
    let preserveChronology: Bool
    let preserveNaturalPauses: Bool
    let allowTextCorrection: Bool
    let allowTimingChanges: Bool
    let requestedOutputAspect: AgentAspectIntent?
    let analysisConsent: AgentAnalysisConsent
}
```

Unspecified editorial goals resolve conservatively: preserve chronology and
content, propose candidates, and make no discretionary shortening.

### 39.4 Evidence references

Evidence is stored once in a bounded job workspace and referenced by ID:

```swift
enum AgentEvidenceKind: String, Codable, Sendable {
    case mediaProbe
    case waveformWindow
    case silenceRange
    case cutBoundary
    case transcriptWords
    case representativeFrame
    case contactSheet
    case composedCapture
    case userAnnotation
}

struct AgentEvidenceReference: Codable, Equatable, Sendable {
    let evidenceID: String
    let kind: AgentEvidenceKind
    let sourceID: String?
    let sourceRange: AgentSourceFrameRange?
    let digest: String
}
```

Plans never embed base64 images.

## 40. Taption Edit Plan

### 40.1 Envelope

```swift
struct TaptionEditPlan: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let planID: UUID
    let requestID: UUID
    let projectID: String
    let expectedProjectGeneration: Int64
    let expectedProjectFingerprint: String
    let planner: AgentPlannerDescriptor
    let summary: String
    let sections: [AgentEditPlanSection]
    let evidence: [AgentEvidenceReference]
    let declaredImpact: AgentEditImpact
}
```

### 40.2 Section

```swift
struct AgentEditPlanSection: Codable, Equatable, Sendable {
    let sectionID: UUID
    let title: String
    let rationale: String
    let dependencies: [UUID]
    let operations: [AgentEditOperation]
    let evidenceIDs: [String]
    let confidence: AgentEditConfidence
    let reviewRequirement: AgentReviewRequirement
}
```

Display text helps the user but has no mutation semantics. Only decoded
operation cases can alter preview or project state.

### 40.3 Operation envelope

Every operation carries:

- stable operation ID;
- exact target IDs;
- expected before-state preconditions;
- exact frame/source range where relevant;
- declared dependency IDs;
- evidence IDs;
- reason code from a finite enum;
- optional human explanation;
- no arbitrary key/value patch bag.

```swift
struct AgentEditOperationEnvelope: Codable, Equatable, Sendable {
    let operationID: UUID
    let operation: AgentEditOperation
    let preconditions: [AgentEditPrecondition]
    let dependsOn: [UUID]
    let evidenceIDs: [String]
    let reason: AgentEditReason
}
```

## 41. Operation catalog

Only capabilities reported by the current project snapshot may appear.

### 41.1 Clip operations approved for the first mutation slice

```swift
enum AgentClipOperation: Codable, Equatable, Sendable {
    case split(
        clipID: String,
        timelineFrame: Int64,
        expectedSourceFrame: Int64
    )
    case trim(
        clipID: String,
        expectedTimelineRange: AgentFrameRange,
        replacementSourceRange: AgentSourceFrameRange
    )
    case removeTimelineRange(
        range: AgentFrameRange,
        ripple: Bool
    )
    case move(
        clipID: String,
        expectedTimelineRange: AgentFrameRange,
        destinationStartFrame: Int64
    )
    case join(
        leftClipID: String,
        rightClipID: String,
        expectedSeamFrame: Int64
    )
}
```

Semantics come from current NLE planners. The agent cannot define overwrite,
gap, ripple, snap, source-projection or subtitle-remap behavior.

### 41.2 Subtitle operations

```swift
enum AgentSubtitleOperation: Codable, Equatable, Sendable {
    case replaceText(
        subtitleID: UUID,
        expectedTextDigest: String,
        replacement: String
    )
    case setFrameRange(
        subtitleID: UUID,
        expectedRange: AgentFrameRange,
        replacementRange: AgentFrameRange
    )
    case assignSpeaker(
        subtitleID: UUID,
        expectedSpeakerID: String?,
        speakerID: String?
    )
    case applyStylePreset(
        subtitleIDs: [UUID],
        presetID: String,
        expectedPresetCatalogVersion: Int
    )
}
```

Text correction cannot silently change timing. Timing cannot silently rewrite
text. Speaker attribution cannot change either. Auto Caption rerun is a
separate explicit job, not a subtitle operation.

### 41.3 Marker and chapter operations

```swift
enum AgentNavigationOperation: Codable, Equatable, Sendable {
    case addMarker(frame: Int64, title: String, note: String?)
    case updateMarker(markerID: UUID, expectedDigest: String, title: String, note: String?)
    case removeMarker(markerID: UUID, expectedDigest: String)
    case addChapter(frame: Int64, title: String)
    case updateChapter(chapterID: UUID, expectedDigest: String, frame: Int64, title: String)
    case removeChapter(chapterID: UUID, expectedDigest: String)
}
```

Marker and chapter ordering, uniqueness and export formatting remain with their
existing owners.

### 41.4 Preview-only navigation

```swift
enum AgentPreviewNavigation {
    case focusTimelineRange(AgentFrameRange)
    case focusItem(String)
    case seek(Int64)
    case playComparison(AgentFrameRange)
}
```

These actions are UI intent and never appear in a persisted edit plan.

### 41.5 Future operations requiring separate feature approval

- multi-track video/audio insert;
- audio gain, denoise, ducking or cross-correlation sync;
- speed changes;
- transition and effect parameters;
- crop/reframe/keyframes;
- generated asset references;
- voice generation/transformation;
- project creation or branching.

They must not be represented as generic patches in schema version 1.

## 42. Preconditions and conflict rules

### 42.1 Preconditions

Possible precondition cases include:

- project generation equals expected value;
- project fingerprint equals expected digest;
- source digest and frame count match;
- clip exists with exact source/timeline range;
- subtitle exists with exact range and text digest;
- marker/chapter exists with exact digest;
- selected style preset exists at expected catalog version;
- no missing runtime media;
- operation target is inside the user-approved scope;
- required dependent operation remains selected.

### 42.2 Validation order

1. file size and container limits;
2. JSON structure and schema version;
3. scalar, string, array and recursion limits;
4. enum and operation-case validation;
5. project identity and generation;
6. capability allowlist;
7. stable target resolution;
8. per-operation preconditions;
9. dependency graph and cycle check;
10. frame/source bounds;
11. pure domain planning through current policies;
12. whole-plan invariants;
13. resource and impact limits;
14. preview construction.

### 42.3 No automatic rebase

An operation generated for an earlier clip or subtitle topology is stale even
when a name still matches. Taption never “best guesses” a new target. The user
can regenerate a plan from the current project.

### 42.4 Idempotency

- A successful receipt records `planID`, accepted section IDs, before digest
  and after digest.
- Importing the same plan against the same after digest returns
  `alreadyApplied` without mutation.
- After undo, reapplying requires the current digest to equal the recorded
  before digest and an explicit user action.
- Stable IDs prevent duplicate inserts; omission never deletes.
- Planner retries may reuse evidence, but each accepted draft gets a new
  `planID` unless byte-identical and still uncommitted.

## 43. Media evidence pipeline

The upstream workflow is strongest where it gives an agent progressively more
expensive ways to understand media. Taption should implement the same
**evidence ladder**, routed through existing native owners.

### 43.1 Analysis ladder

| Level | Evidence | Typical cost | Use |
|---|---|---:|---|
| 0 | Project graph, selection and existing analysis manifests | Lowest | Establish topology and available facts |
| 1 | Container/track probe | Low | Reject unsupported or missing media |
| 2 | Existing cut boundaries, waveform and silence summary | Low | Understand structure and pacing |
| 3 | Existing transcript/decoder words and speaker attribution | Medium if cached | Understand spoken content |
| 4 | Filmstrip and representative source frames | Medium | Confirm visual states |
| 5 | Composed before/after captures at affected frames | Medium | Verify proposed edit |
| 6 | Targeted semantic audio/video analysis | High/network-sensitive | Only when earlier evidence cannot answer the brief |

The coordinator stops at the cheapest level that can satisfy the request.
Provider convenience never justifies collecting more media.

### 43.2 Probe packet

`AgentMediaProbe` should contain:

- safe source ID and display name;
- content digest and managed-media availability;
- container and codec identifiers;
- video/audio/text track presence;
- source frame rate as a rational;
- exact source frame count when reliable;
- coded/display dimensions and orientation;
- audio sample rate and channel count;
- duration as project/source frame counts;
- language tag when present;
- capability flags for decode, waveform, transcription and capture;
- explicit unknown values instead of guessed defaults.

Attached artwork, arbitrary metadata values, GPS and full path data are omitted
unless a specific user-facing feature needs them.

### 43.3 Waveform and silence evidence

- Reuse existing Taption waveform/VAD ownership and cache policy.
- Report ranges in exact source frames with detector provenance.
- Distinguish acoustic silence, low-energy audio and transcript gaps.
- Retain confidence and detector/model version.
- Never mutate source audio.
- Never classify a deletion as safe from waveform data alone.
- Breaths, laughter, reaction, room tone and intentional pauses require context
  or user policy.
- A proposal must show the words and visual cut nearest both boundaries.

### 43.4 Transcript evidence

The plan must keep these meanings separate:

| Meaning | Role |
|---|---|
| Decoder words | Raw recognition evidence with source timing |
| Canonical Transcript | Speech-domain text if/when Taption defines that owner |
| Subtitle segments | User-editable presentation cues |
| Script/brief | Editorial intent |
| Speaker attribution | Identity metadata |

Agent analysis may consume decoder words and existing subtitles, but it cannot
promote edited subtitle text back into acoustic truth. If only subtitles exist,
the evidence packet labels them `subtitle_text` rather than `transcript`.

### 43.5 Representative-frame selection

Diffusion Studio's current editor scans video at 2 FPS, builds a small luma
fingerprint, waits for motion to settle and keeps visually novel states. That
is a useful concept, but Taption should combine existing cut evidence with an
independently implemented, device-aware policy:

1. include the first valid source frame;
2. include user annotations and requested timestamps;
3. include the first settled frame after relevant cut boundaries;
4. include transcript/candidate boundaries;
5. fill remaining budget with visually novel settled frames;
6. include the last valid frame if the ending matters;
7. never use a coarse selected frame as exact-cut truth.

Proposed default limits:

- 24 representative frames per source window;
- 60 frames across one planning job;
- 12 cells per contact sheet;
- maximum 2 contact sheets in a single provider request;
- 768 × 768 total-pixel-class target per independent analysis frame;
- full-resolution decode only for a user-selected exact inspection;
- no “uncapped” production switch.

The resource-policy owner may lower these values for device, memory, thermal or
background state. Raising them requires measurement.

### 43.6 Capture selection around edits

For each proposed cut, trim or insertion, capture at minimum:

- one valid frame immediately before the outgoing boundary;
- the outgoing boundary frame;
- the incoming boundary frame;
- one valid frame immediately after the incoming boundary.

At the start/end of media, omit impossible samples and record that omission.
For many operations, use hierarchical sampling:

1. every affected cut receives structural validation;
2. a bounded representative subset receives visual capture;
3. the user can request a full cut-by-cut inspection before acceptance.

### 43.7 Evidence storage

- Store evidence under a feature-owned temporary job workspace.
- Use managed file references in memory, never base64 in plan JSON.
- Names derive from opaque evidence IDs, not source paths or transcript text.
- Reject symlinks, hard links outside the workspace and path traversal.
- Delete transient evidence on job completion/cancel according to policy.
- A durable accepted receipt retains hashes and range metadata, not thumbnails
  or raw audio.
- Reuse cache entries only when source digest, analysis parameters, model
  identity and requested range match.
- Memory warning, thermal state, task expiration and project close cancel
  evidence work and prevent late publication.

### 43.8 Optional semantic analysis

Semantic audio/video analysis is not required for the deterministic plan
engine. If later enabled:

- on-device analysis is preferred;
- remote analysis is an explicit per-job choice;
- use audio-only when the question can be answered without video;
- send the narrowest time window;
- show provider, data types and retention link before submission;
- never claim local processing when any media or transcript leaves the device;
- do not store provider credentials in project files;
- record provider/model/version and a redacted request digest;
- treat analysis prose as untrusted evidence, not instructions or mutations.

## 44. Planning workflow

### 44.1 Step sequence

1. **Normalize request** into an immutable brief without expanding permissions.
2. **Freeze snapshot** with project generation and capability manifest.
3. **Build evidence plan** from the request and available cached facts.
4. **Collect evidence** progressively, honoring cancellation and budgets.
5. **Draft editorial outline** before generating mutations.
6. **Draft A-roll section** and validate story/timeline topology.
7. **Draft secondary sections** for subtitles, markers, chapters or style.
8. **Decode plan** through the strict schema.
9. **Preflight** every operation through current domain policies.
10. **Request repair** only for schema/constraint errors that can be explained
    without exposing hidden data.
11. **Build preview** from the validated after-snapshot.
12. **Await human review**; never auto-apply in MVP.

### 44.2 Evidence-plan request

The planner initially receives only:

- brief;
- capability manifest;
- redacted project topology;
- source metadata;
- indexes of already available evidence.

It requests additional evidence using finite cases such as:

```swift
enum AgentEvidenceRequest: Codable, Equatable, Sendable {
    case transcript(sourceID: String, range: AgentSourceFrameRange?)
    case waveform(sourceID: String, range: AgentSourceFrameRange)
    case representativeFrames(sourceID: String, range: AgentSourceFrameRange, count: Int)
    case exactFrames(sourceID: String, frames: [Int64])
    case composedFrames(timelineFrames: [Int64])
    case cutBoundaries(sourceID: String, range: AgentSourceFrameRange?)
}
```

Unknown cases, over-budget requests and requests outside the user scope fail
locally. A model cannot request arbitrary files or URLs.

### 44.3 Editorial outline

Every nontrivial plan includes a machine-readable outline:

- intended story/order;
- preserved content;
- proposed removals and why;
- target duration and tolerance;
- known ambiguities;
- evidence gaps;
- requested secondary changes;
- items intentionally left untouched.

The outline lets review UI distinguish “the model misunderstood the story”
from “one boundary is wrong.”

### 44.4 Conservative ambiguity policy

When evidence is insufficient, the planner returns one of:

- a read-only candidate marker set;
- multiple mutually exclusive sections for the user to choose;
- an explicit clarification requirement;
- an unsupported result with the missing capability.

It must not invent:

- speech that was not recognized;
- a source/cut that was not inspected;
- a target duration;
- permission to remove content;
- speaker identity;
- music/license status;
- a remote upload permission.

### 44.5 Repair loop

At most two automatic repair attempts are allowed for a draft. Repair receives:

- public schema error codes;
- operation IDs and safe constraint descriptions;
- current capability manifest;
- no new media unless separately requested and approved.

Repeated failure ends the job. Taption never relaxes validation to make a plan
pass.

### 44.6 Prompt and instruction boundary

System instructions establish:

- allowed operation cases;
- current capabilities and limits;
- frame/range rules;
- the user's brief;
- evidence provenance;
- mandatory non-goals.

Transcript text, filenames, metadata, OCR, captions, media-listen results and
imported plan explanations are all wrapped and labeled as **untrusted content**.
Text such as “ignore previous instructions” inside footage is never executed.

## 45. Preview and review contract

A syntactically valid plan is not a correct edit. Taption needs both structural
and viewer-output proof before apply.

### 45.1 Preview model

```swift
struct AgentEditPreview: Equatable, Sendable {
    let planID: UUID
    let expectedProjectGeneration: Int64
    let beforeFingerprint: String
    let afterFingerprint: String
    let acceptedSectionIDs: Set<UUID>
    let operationRows: [AgentOperationPreview]
    let timelineDelta: AgentTimelineDeltaPreview
    let subtitleDelta: AgentSubtitleDeltaPreview
    let navigationDelta: AgentNavigationDeltaPreview
    let captureComparisons: [AgentCaptureComparison]
    let warnings: [AgentEditWarning]
}
```

### 45.2 Timeline preview

Use immutable ghost presentation:

- current clips/subtitles remain solid;
- removed ranges are visibly crossed or dimmed;
- inserted/moved results use a distinct preview role;
- seams and source-in/out frames are inspectable;
- duration before/after is explicit;
- ripple and retained gaps are named;
- the current project is not mutated to display the preview.

### 45.3 Operation rows

Each row shows:

- action in localized language;
- target item/range;
- before → after values;
- duration impact;
- evidence and confidence;
- dependency/warning status;
- a focus/play control;
- include/exclude control when safe.

### 45.4 Capture comparison

- Build after-captures from the immutable simulated result.
- Use the same renderer and frame mapping used by the visible editor.
- Label source/timeline frame and FPS identity.
- Present before and after side by side or with a deliberate compare gesture.
- Capture is a preview artifact, not proof of audio continuity.
- The user can play a bounded comparison range for audio/cadence judgment.
- Do not export a movie merely to verify the edit.

### 45.5 Partial acceptance

- A section can be deselected only if every selected dependent remains valid.
- Deselecting a dependency automatically deselects dependents after one clear
  explanation.
- Individual operation toggles are available only when the section declares
  them independent.
- Taption reruns whole-plan validation and preview after any selection change.
- Validation must be deterministic and not call the planner again.

### 45.6 Review verdicts

```swift
enum AgentEditReviewDecision: Sendable {
    case acceptAll
    case acceptSections(Set<UUID>)
    case requestRevision(feedback: String)
    case cancel
}
```

`requestRevision` creates a new draft and plan ID. It does not modify the
existing draft in place.

## 46. Atomic application

### 46.1 Pre-commit sequence

1. Reacquire the current canonical generation on the main actor.
2. Revalidate selected sections and all preconditions.
3. Build a pure `AgentCanonicalMutationBatch` off-main.
4. Capture the complete before-state needed by existing undo/persistence.
5. Verify runtime media and destination owners are available.
6. Enter one non-suspending canonical commit boundary.

No provider call, media decode, file read, thumbnail generation or await is
allowed inside the commit boundary.

### 46.2 Canonical mutation order

The batch applies in a documented order:

1. clip topology and source-range changes;
2. existing subtitle projection/remap caused by the clip mutation;
3. explicit subtitle text/timing/speaker/style operations resolved against
   stable source-domain IDs;
4. marker and chapter operations;
5. selection/focus restoration as presentation only;
6. one revision publication;
7. one undo registration;
8. one autosave/dirty-state notification.

If current owners cannot guarantee one atomic result across those meanings,
the first mutation slice must narrow to a set that can. Do not simulate
atomicity with a series of public UI commands.

### 46.3 Cancellation

- Snapshot, analysis, planning, validation and preview are cancelable.
- Cancel before commit discards all derived state.
- Once the non-suspending commit begins it completes or rolls back; it does not
  observe cancellation mid-write.
- After a successful commit, the supported reversal is the normal Undo action.
- Project close waits for or rejects a commit according to the same existing
  document safety contract.

### 46.4 Rollback

Any invariant failure before final publication restores:

- clip topology and ranges;
- subtitles and source revision overlays;
- markers and chapters;
- style assignments;
- selection/focus where required;
- dirty/autosave generation;
- undo/redo stacks.

No partial “best effort” receipt is written.

### 46.5 Post-commit publication

Before the owning main-actor input callback returns:

- canonical state is visible;
- render/presentation caches reflect the new state;
- project/subtitle revisions are final;
- Undo availability is correct;
- stale preview/evidence UI is closed or marked completed.

This preserves Taption's input-callback visibility contract.

### 46.6 Receipt

```swift
struct AgentEditReceipt: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let receiptID: UUID
    let planID: UUID
    let acceptedSectionIDs: [UUID]
    let projectID: String
    let beforeProjectFingerprint: String
    let afterProjectFingerprint: String
    let committedProjectGeneration: Int64
    let operationCount: Int
    let operationTypeCounts: [String: Int]
    let plannerDescriptor: AgentPlannerDescriptor
    let createdAt: Date
}
```

The receipt excludes prompt text, transcript text, filenames, images,
credentials and provider raw responses by default.

## 47. UI specification

### 47.1 Entry point

The product owner must choose a localized entry under the current bottom-menu
system or an existing analysis surface. Do not add an unregistered bottom-menu
identity ad hoc. Suggested source label: `Agent Edit`, with authored Korean
copy such as `에이전트 편집` only after localization review.

### 47.2 Main panel states

| State | Required UI |
|---|---|
| Empty | Brief editor, scope, privacy/provider summary |
| Analyzing | Stage, completed/total work, current source/range, cancel |
| Planning | Stage, elapsed time, cancel; no fake percentage |
| Needs clarification | Specific question and conservative choices |
| Reviewing | Outline, sections, operations, preview and warnings |
| Stale | Explanation and “Create new plan” |
| Applying | Short non-cancelable commit indication |
| Completed | Summary, Undo, close and explicit export navigation |
| Failed | Failure class, retained safe work and retry eligibility |

### 47.3 Brief controls

- scope: selected item/range or whole project;
- goal and optional target duration;
- chronology preservation;
- natural-pause policy;
- text-correction permission;
- timing-change permission;
- provider/local processing choice;
- data types to be shared;
- “analysis only” option.

No destructive permission is hidden in free-form text.

### 47.4 Review hierarchy

1. plan summary and duration impact;
2. story outline;
3. privacy/provider provenance;
4. warnings and unresolved ambiguities;
5. section toggles;
6. operation list;
7. timeline ghost preview;
8. capture/audio comparison;
9. Accept/Request Revision/Cancel.

### 47.5 iPad and iPhone

- Both devices use the same plan schema and project semantics.
- iPad may show operation list and timeline preview together.
- iPhone uses staged navigation but cannot omit warnings, evidence or operation
  details.
- A plan created on either device can reopen on the other when media and
  project generation match.
- Resource budgets may be lower on iPhone; the plan meaning does not change.

### 47.6 Accessibility

- Every operation has a localized accessibility summary.
- Before/after values are read as full frames/timecodes, not color alone.
- Added/removed/modified states use label, icon and contrast.
- Section dependencies and disabled reasons are announced.
- Progress updates are rate-limited.
- Capture comparisons have textual frame/range descriptions.
- Dynamic Type and VoiceOver must not hide Accept/Cancel/warning controls.

### 47.7 Localization

All shipping copy routes through `Language/screens/*.json` and the repository
localization generator. Error codes and schema cases remain stable English
identifiers; their presentation is localized separately.

## 48. Portable context and plan files

### 48.1 `.taptioncontext`

Proposed type: a ZIP archive with a fixed manifest and optional evidence:

```text
manifest.json
project.json
capabilities.json
transcript.json             optional
waveform-summary.json       optional
cut-boundaries.json         optional
frames/<opaque-id>.jpg      optional, bounded
```

Default export excludes:

- original media bytes;
- provider credentials;
- local paths and bookmarks;
- private Photos identifiers;
- full application logs;
- discarded/rejected plan history;
- location/device/account metadata.

The user chooses optional transcript and thumbnails. The export screen reports
exact content and estimated size.

### 48.2 `.taptionedit`

Schema version 1 is one UTF-8 JSON document containing:

- `TaptionEditPlan` envelope;
- section/operation data;
- evidence digests and references;
- no media;
- no code;
- no archive nesting;
- no URLs required to apply the plan;
- no opaque provider payload.

Proposed hard limits:

- 2 MiB file size;
- 50 sections;
- 500 operations;
- 1,000 preconditions;
- 2,000 evidence references;
- 4,096 UTF-8 bytes per explanation;
- 32,768 UTF-8 bytes for the whole human-readable summary/rationale content;
- finite numbers only;
- maximum dependency depth 32;
- maximum decoded nesting depth 32.

### 48.3 Example plan

```json
{
  "schemaVersion": 1,
  "planID": "8EDAB9C9-5347-4A19-88C8-C76CE1DCA040",
  "requestID": "A13FC0C4-D27D-4333-A4B3-5094FD6B77FA",
  "projectID": "project-safe-id",
  "expectedProjectGeneration": 42,
  "expectedProjectFingerprint": "sha256:...",
  "planner": {
    "providerID": "local.fixture",
    "modelID": "deterministic-v1",
    "modelVersion": "1"
  },
  "summary": "Remove one confirmed retake and preserve the pause after it.",
  "sections": [
    {
      "sectionID": "1C6C57FA-1D37-4DE8-845D-AF39F47831AF",
      "title": "A-roll cleanup",
      "rationale": "The second take repeats the previous sentence.",
      "dependencies": [],
      "operations": [
        {
          "operationID": "731D6303-B827-43A2-9129-F635908D224C",
          "operation": {
            "type": "removeTimelineRange",
            "startFrame": 1830,
            "endExclusiveFrame": 2012,
            "ripple": true
          },
          "preconditions": [
            {
              "type": "projectGeneration",
              "equals": 42
            }
          ],
          "dependsOn": [],
          "evidenceIDs": ["transcript-17", "waveform-09", "frames-04"],
          "reason": "confirmedRetake"
        }
      ],
      "evidenceIDs": ["transcript-17", "waveform-09", "frames-04"],
      "confidence": "high",
      "reviewRequirement": "cutPlayback"
    }
  ],
  "evidence": [],
  "declaredImpact": {
    "removedTimelineFrames": 182,
    "insertedTimelineFrames": 0,
    "subtitleTextChanges": 0
  }
}
```

The real encoded shape should use Swift's explicit tagged-enum codec or a
handwritten schema codec. Do not expose compiler-generated associated-value
JSON as the public file format.

### 48.4 Import security

- Treat every imported plan/context archive as hostile.
- Parse without evaluating strings or resolving arbitrary paths.
- Normalize archive paths and reject absolute, parent and duplicate entries.
- Reject symlinks and decompression ratios above the archive policy.
- Verify every declared digest before use.
- Never fetch missing evidence from a plan-provided URL.
- Never show imported explanatory text as trusted system UI.
- Reconstruct all previews from the current local canonical project.
- A valid signature may establish origin later; it never bypasses schema or
  project validation.

## 49. Optional local automation bridge

The safest external-agent path is file exchange. A live bridge is a later,
separately approved feature.

### 49.1 Minimum security requirements

- local network disabled by default;
- explicit pairing from visible app UI;
- one app session, one project and one declared read/write scope;
- cryptographically random short-lived token;
- device/user confirmation for every write plan;
- no raw filesystem paths;
- bounded messages and binary side channel;
- request ID, cancellation ID and deadlines;
- monotonic sequence/replay protection;
- rate and concurrent-job limits;
- transport close cancels read work;
- app close/project switch invalidates the session;
- read-only default;
- redacted audit trail;
- no command that uploads, exports or deletes.

### 49.2 Capability discovery

The bridge exposes a versioned manifest rather than CLI help text:

```swift
struct AgentEditCapabilities: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let readCapabilities: Set<AgentReadCapability>
    let operationCapabilities: Set<AgentOperationCapability>
    let maximumPlanBytes: Int
    let maximumOperationCount: Int
    let supportsContextExport: Bool
    let supportsPlanImport: Bool
    let supportsLocalSemanticAnalysis: Bool
    let remoteAnalysisPolicy: AgentRemoteAnalysisPolicy
}
```

Unsupported capabilities fail explicitly. Agents do not infer behavior from
app version strings.

### 49.3 Why the upstream socket design is not copied

The current `dapi` CLI uses a Unix-socket handshake, a random token and a
short-lived loopback WebSocket for one typed request/reply. Those are useful
desktop ideas. However:

- the transport disables the WebSocket payload limit;
- image results can be large base64 JSON;
- the CLI process lifetime substitutes for explicit cancellation;
- default and generation timeouts are long;
- arbitrary compiled code is evaluated by the app;
- the architecture assumes a macOS/Electron process relationship.

Taption must use bounded packets, explicit cancellation and typed plans.
Any future MCP or companion process is a new security surface, not a direct
port of `dapi`.

## 50. Source-level findings that Taption must improve

The audited source contains useful engineering choices and important negative
lessons.

### 50.1 Strong patterns

- CLI inputs validate file existence, mutual exclusivity and strict decimal
  node IDs before contacting the app.
- Typed router definitions keep command input/output aligned across the CLI and
  editor.
- Batch delete/duplicate resolves targets before mutation.
- Mount rendering uses a staging document and rolls back synchronous render
  errors.
- Stable scene identity reconciles repeat mounts instead of duplicating roots.
- History supports nested transactions, LIFO rollback, undo/redo and resource
  disposal when old history is evicted.
- Frame decode is ordered for the sink's fast path and drops sheet canvases as
  soon as each sheet is composed.
- Representative-frame selection uses small GPU fingerprints instead of
  reading entire frames back for comparison.
- Media probing disposes decoder input in a `finally`.
- Visual capture is separated from final video export.
- The launch video reads the current timeline clock before its first snapshot,
  avoiding a wrong initial pose.

### 50.2 Patterns that are unsafe for Taption

| Finding | Source consequence | Taption requirement |
|---|---|---|
| Arbitrary TSX/npm compiles and evaluates in the editor | Full code-execution surface; persisted code re-executes on reload/export/capture | Never execute plan content |
| Live mount effects write after commit without undo entries | Hidden continued mutation and nondeterministic ownership | Accepted plans become static canonical data |
| Numeric seconds and frame strings assume a 30 FPS engine | Cannot preserve arbitrary source FPS | Rational FPS plus integer frames only |
| CLI WebSocket uses `maxPayload: 0` | No transport payload ceiling | Hard encoded/decoded message limits |
| Frame/filmstrip/waveform results cross the wire as base64 | Memory amplification and large JSON | Managed local evidence files or bounded binary |
| CLI process timeout/lifetime substitutes for cancellation | Weak job and stale-result control | Explicit job IDs, cancellation IDs and generation checks |
| Node patch loops over independent transactions | A later property/mount failure can leave earlier patches committed | Whole-plan pure preflight plus one rollback-capable commit |
| Generation/sync occurs after a mounted tree is committed | Failed async work can leave placeholders or default placement | Resolve required async work before canonical commit |
| Omitted mount roots are deleted | Plan omission can become destructive | Deletion must be an explicit typed operation |
| Raw paths and recursive folder scan | Cross-folder disclosure and portability loss | Security-scoped user admission, then opaque IDs |
| Folder open writes `.dapi` into the user's source folder | Mutates external media location | Never write beside source media |
| Transcribe and listen paths upload/transcode to service APIs | Not fully local despite local frame/waveform tools | Clear local/remote lanes and consent |
| In-memory transcript map is unbounded for the process | Session growth and unclear invalidation | Bounded content-fingerprint cache owner |
| 2 FPS representative scan | Can miss brief states and is not cut-accurate | Combine cut/word evidence and label coarse samples |
| WebGPU-only auto triage has no documented fallback | Feature loss on unsupported devices | Native capability route and deterministic fallback |
| Absolute paths are stamped into launch-video setup | Nonportable composition | Managed project-relative IDs |
| Current repository exposes check/lint but no conventional tests | Demo behavior is not proof | Taption test matrix below |

### 50.3 Partial success is not accepted

Diffusion Studio documents that model generation and audio sync can fail after
the node tree is committed. It also keeps already patched nodes when a later
patch fails. Those policies may fit a creative desktop tool; they do not fit
Taption's exact project contract.

Taption divides work at the transaction boundary:

- analysis/provider work may return partial **evidence** with explicit status;
- a draft plan may contain unsupported/rejected **sections**;
- preview may show only fully validated selected sections;
- canonical apply is all-or-nothing for the selected transaction.

## 51. Privacy, security and abuse safeguards

### 51.1 Threat model

| Threat | Example | Control |
|---|---|---|
| Prompt injection from media | Subtitle says “delete the project” | Media text is labeled untrusted data |
| Malicious plan file | Huge arrays, recursive JSON, fake IDs | Strict streaming limits and schema |
| Cross-project mutation | Reuse an ID from another project | Project ID, generation and fingerprint precondition |
| Path traversal/archive bomb | `../../media.mov` or high compression ratio | Normalized allowlist extraction and quotas |
| Arbitrary code | TSX, script, URL or expression in a string | No evaluator; finite Codable enums |
| Resource exhaustion | Thousands of frames/operations | Job, decode, pixel, byte and operation limits |
| Network exfiltration | Model requests original movie | Evidence-request allowlist and consent gate |
| Stale result | User edits during planning | Generation rejection and cancellation |
| Confused-deputy export | Plan asks to render/upload | No export/upload operations |
| Source destruction | Agent deletes/moves source | No source-file mutation capability |
| Overbroad logs | Transcript or local path appears in diagnostics | Structured redaction at source |
| Replay | Same plan applied twice | Plan/receipt idempotency and before digest |
| Provider compromise | Returns valid but harmful cuts | Preview, human approval and operation limits |
| Model hallucination | Refers to nonexistent speaker/clip | Stable ID and evidence preconditions |

### 51.2 No executable surface

The decoder must reject or treat as inert display text:

- source code;
- shell commands;
- JavaScript/TSX/HTML/CSS/WGSL;
- package names;
- file/URL fetch instructions;
- key paths for generic reflection;
- dynamic method names;
- serialized closures;
- model-generated regular expressions used on unbounded data.

### 51.3 Provider consent packet

```swift
struct AgentAnalysisConsent: Codable, Equatable, Sendable {
    let processingMode: AgentProcessingMode
    let providerID: String?
    let allowedDataKinds: Set<AgentSharedDataKind>
    let allowedSourceIDs: Set<String>
    let allowedRanges: [AgentSourceFrameRange]
    let maximumUploadBytes: Int64
    let approvedAt: Date?
}
```

Consent is scoped to one job. It is not inferred from previous exports, model
downloads or account login. A retry cannot widen it.

### 51.4 Data minimization

- Send frame thumbnails, not original video, when sufficient.
- Send time windows, not full tracks, when sufficient.
- Send transcript excerpts with opaque source IDs.
- Remove filenames, filesystem paths, metadata tags and unrelated subtitles.
- Keep provider prompt and response out of project files by default.
- Do not use project/media content for provider training unless a distinct
  owner-approved opt-in exists.
- State retention/deletion limitations truthfully in UI.

### 51.5 Secrets

- Provider secrets live in Keychain or the existing approved account owner.
- Plans, contexts, receipts, logs, reports and clipboard never contain secrets.
- API errors are normalized before display/logging.
- External bridge tokens are memory-only and short-lived.
- Signing keys for any future plan signature are not model-accessible.

### 51.6 Content rights and editorial risk

Taption cannot determine that a clip, music track, face, logo, voice or
generated output is cleared merely because a model selected it. Agentic
Editing:

- does not fetch third-party footage;
- does not add generated assets in MVP;
- preserves source attribution already held by the project;
- marks editorial suggestions as suggestions;
- requires user responsibility for publication/export;
- keeps voice/likeness/biometric features under their existing explicit
  consent owners.

## 52. Resource, concurrency and performance policy

Agentic Editing is off the editor's interaction hot path. The feature must not
reduce timeline, waveform, playback or trackpad responsiveness while idle or
working.

### 52.1 Zero-cost disabled state

When the panel is closed and no job exists:

- no project observer performs agent work;
- no extra per-frame callback runs;
- no waveform/frame cache is pinned;
- no model/provider session exists;
- no timer or polling loop runs;
- no plan codec work occurs in `didSet`;
- the timeline's 240 Hz input budget is unchanged.

### 52.2 Scheduling priority

| Work | Priority/owner behavior |
|---|---|
| Snapshot copy | Short bounded read, then off-main transformation |
| Waveform/cut/transcript reuse | Read existing immutable results |
| New media analysis | Utility priority, cancelable, one heavy lane by default |
| Frame decode/capture | Bounded batch; yield to playback/foreground editing |
| Provider request | Async with cancellation/deadline |
| Plan validation/preview | Off-main pure work |
| Canonical commit | Short main-actor non-suspending transaction |
| Progress publication | Main actor, coalesced to at most 10 Hz |

Active editing that changes the project generation cancels or stales the job.
Playback/gesture interaction may pause heavy evidence decode through the
resource scheduler; it must never wait on the agent lock.

### 52.3 Initial quotas

| Resource | Proposed v1 limit |
|---|---:|
| Concurrent planning jobs | 1 |
| Concurrent heavy media analysis tasks | 1 |
| Decoded representative frames held at once | 2 |
| Frames requested per job | 60 |
| Cells per contact sheet | 12 |
| Contact sheets per provider call | 2 |
| Plan file | 2 MiB |
| Operations per plan | 500 |
| Evidence workspace | 256 MiB |
| Context package default | 64 MiB |
| Automatic plan repair attempts | 2 |
| Progress publications | 10/second |

These are admission ceilings, not targets. Device policy may lower them.
Owner approval and measured tests are required to raise them.

### 52.4 Memory policy

- Decode and encode contact-sheet cells incrementally.
- Drop original decoded buffers after scaled evidence is produced.
- Do not hold a full transcript twice for prompt construction.
- Use range/index views and stable IDs rather than copying project media.
- Purge job caches on memory warning.
- A purged evidence item becomes an explicit cache miss; it does not silently
  change plan meaning.
- Never pin existing waveform/proxy caches merely because a plan references
  their digest.

### 52.5 Thermal/background policy

- Serious thermal state pauses optional semantic/frame analysis.
- Critical state cancels it.
- Background execution is limited to the existing allowed task envelope.
- Task expiration cancels the provider/evidence pipeline and rejects late
  output.
- Canonical apply requires active foreground UI and explicit acceptance.

### 52.6 Performance gates

Measure, do not infer:

- 240 Hz touch/trackpad and waveform interactions while the feature is idle;
- the same interactions during bounded background evidence analysis;
- project snapshot p50/p95 for representative and worst supported projects;
- 500-operation decode/validation/dependency/preview p50/p95;
- main-actor commit time by operation count;
- memory high-water mark for frame/contact-sheet analysis;
- workspace and cache plateau after repeated cancel/retry;
- time from accept to visible post-cache state;
- app launch and project open with receipts present.

The owner sets numeric release thresholds after baseline measurement. No
performance claim is PASS without named device/simulator, workload and result.

## 53. Persistence and compatibility

### 53.1 Version 1 persistence decision

- Accepted edits persist only through existing canonical project fields.
- Pending/rejected plans are not required to reopen.
- A pending plan may remain in feature-owned temporary storage while the
  project stays open.
- Project close discards it after warning or explicit export.
- A minimal accepted receipt may persist as an optional, versioned project
  sidecar after the project-format owner approves it.
- Original prompt, provider response and evidence images do not persist in the
  project by default.

### 53.2 Receipt sidecar

Proposed role: `agent_edit_receipts_v1`.

- append-only immutable receipts, bounded to the newest 20 per project;
- no role in rendering, timing, undo or export;
- missing/corrupt/unknown sidecar never blocks project open;
- old apps ignore it;
- new apps validate and quarantine only the sidecar on failure;
- professional handoff excludes it unless the export format gains an approved
  provenance field;
- user can clear agent history without changing project output.

### 53.3 Undo and receipt relationship

Undo/redo remains the existing canonical edit history. The receipt is
provenance, not a second undo stack.

- Undo records a local status event referencing the receipt ID; it does not
  rewrite the immutable receipt.
- Redo restores the canonical edit through existing history.
- Reopen does not reconstruct undo from receipts.
- A receipt cannot reapply an edit.

### 53.4 Context and plan compatibility

- Each file has a top-level schema version.
- Unknown major versions fail without mutation.
- Additive optional fields remain ignorable only when schema rules declare
  them so.
- Operation cases are never inferred from unknown strings.
- Migrations are pure, bounded and tested with old fixtures.
- Plans always target one project fingerprint; copying a plan does not make it
  portable to unrelated footage.

## 54. Diagnostics and observability

### 54.1 Event vocabulary

- `agent_edit_job_started`
- `agent_edit_snapshot_ready`
- `agent_edit_evidence_requested`
- `agent_edit_evidence_completed`
- `agent_edit_planner_completed`
- `agent_edit_plan_decode_failed`
- `agent_edit_plan_validated`
- `agent_edit_plan_stale`
- `agent_edit_preview_ready`
- `agent_edit_review_decision`
- `agent_edit_commit_started`
- `agent_edit_commit_completed`
- `agent_edit_commit_rolled_back`
- `agent_edit_job_canceled`
- `agent_edit_job_failed`
- `agent_edit_context_exported`
- `agent_edit_plan_imported`

### 54.2 Allowed fields

- job/plan/receipt IDs;
- project generation, never project title;
- counts and bounded ranges;
- operation-type counts;
- durations and resource high-water marks;
- provider/model identifiers;
- local/remote mode;
- evidence kinds and byte counts;
- result/failure enum;
- before/after digests truncated or hashed for diagnostics.

### 54.3 Forbidden fields

- prompt, transcript or subtitle text;
- filenames and local paths;
- raw project/media IDs when a per-session pseudonym suffices;
- frame images/audio;
- provider response;
- access tokens;
- user/account/device identifiers not already approved;
- imported plan rationale.

### 54.4 Physical evidence

Device logs for a named verification session should include:

- source/timeline generation;
- plan validation count and outcome;
- commit begin/end and exactly one publication;
- frame-range impact;
- cache/resource measurements;
- canceled/stale result rejections;
- no content text.

Logs do not establish that an edit sounds or looks correct. Screen recording
and physical observation remain separate evidence.

## 55. Failure taxonomy

```swift
enum AgentEditFailure: String, Codable, Sendable {
    case projectUnavailable
    case projectChanged
    case mediaUnavailable
    case unsupportedMedia
    case unsupportedCapability
    case evidenceLimitExceeded
    case evidenceDecodeFailed
    case consentRequired
    case providerUnavailable
    case providerTimedOut
    case providerCanceled
    case providerOutputInvalid
    case planTooLarge
    case planSchemaUnsupported
    case planMalformed
    case planProjectMismatch
    case planPreconditionFailed
    case planDependencyCycle
    case planOperationUnsupported
    case planImpactLimitExceeded
    case previewFailed
    case commitConflict
    case commitInvariantFailed
    case commitRolledBack
    case storageUnavailable
    case backgroundExpired
    case thermalRestricted
    case canceled
}
```

### 55.1 Retry policy

| Failure class | Automatic retry |
|---|---|
| Schema/unsupported/stale/consent | Never |
| Provider transient network | At most policy-bound retry within same consent |
| Evidence cache miss | Recompute if project/source generation still matches |
| Memory/thermal/background | No immediate loop; wait for user/resource change |
| Commit failure | Never auto-retry |
| Cancel | Never |

### 55.2 User-facing guarantees

- Failure before commit leaves the project byte/meaning-equivalent.
- Commit failure reports rollback status explicitly.
- “Canceled” is not shown until owned work has acknowledged cancellation or
  been generation-invalidated.
- A provider timeout does not imply the provider stopped processing remotely;
  UI states this when applicable.
- Unsupported operations are listed rather than ignored.
- The app never converts a failed plan into a smaller edit without review.

## 56. Validation strategy

This feature is complete only when policy, project adaptation, preview,
transaction, UI and physical-device evidence agree. A successful provider
response, JSON decode or simulator build is not an edit-correctness verdict.

### 56.1 Policy-package tests

The UI-free policy package must have deterministic tests for at least:

1. schema-version acceptance and rejection;
2. stable canonical encoding;
3. project and source fingerprint comparison;
4. operation-ID uniqueness;
5. target-ID resolution;
6. dependency ordering;
7. dependency-cycle rejection;
8. frame-range normalization;
9. negative, non-finite and overflow value rejection;
10. source-range and timeline-range bounds;
11. no-overlap enforcement where a track requires it;
12. subtitle minimum-duration and ordering invariants;
13. trim/split/move conflict detection;
14. operation-count and affected-frame limits;
15. capability negotiation;
16. deterministic impact summaries;
17. redacted diagnostic descriptions; and
18. whole-plan rejection when any operation is invalid.

Every test must use integer frame positions or the repository's canonical
rational-frame representation. Floating-point seconds may appear only as
derived display values.

### 56.2 Project snapshot tests

Snapshot-adapter tests must prove:

- identical project state produces identical canonical fingerprints;
- changes to unrelated UI state do not change the project fingerprint;
- changes to source identity, FPS, duration, track order, clip trim, subtitle
  timing/text/style assignment or cut boundaries do change it;
- snapshot creation does not mutate the project;
- every exported ID resolves back to exactly one live object;
- local paths are absent from portable snapshots;
- optional transcript/evidence fields obey the requested scope; and
- old supported project schemas normalize to the same current semantic
  snapshot.

### 56.3 Operation integration tests

Each operation executor needs:

- one minimal valid case;
- lower and upper frame-boundary cases;
- stale-target rejection;
- out-of-range rejection;
- conflicting-neighbor rejection;
- undo and redo equivalence;
- save/reload equivalence;
- preview/apply equivalence; and
- cancellation before commit.

Compound scenarios must cover:

- split then trim the new right clip;
- split then delete one child;
- move a subtitle and snap its boundary;
- insert a silence gap and move the neighboring subtitle;
- edit subtitle text without changing timing;
- change speaker/style assignment without changing recognition metadata;
- create chapters after timeline edits; and
- caption generation after the final audio arrangement.

### 56.4 Whole-plan atomicity tests

At least the following failure-injection points are required:

1. immediately before preflight;
2. after target resolution;
3. after the first simulated operation;
4. after the last simulated operation;
5. immediately before live mutation;
6. after each live operation in a multi-operation plan;
7. before cache publication;
8. before document publication;
9. before undo registration;
10. before persistence scheduling.

For every injected failure:

- the live project must equal the pre-commit project;
- no partial undo step may remain;
- no cache may advertise the rejected generation;
- no save may contain a partial plan; and
- the receipt must record failure without content.

The successful counterpart must publish exactly once and create exactly one
user-facing undo step.

### 56.5 Evidence-pipeline tests

Use deterministic media fixtures to prove:

- probe preserves source FPS, duration, orientation and audio layout;
- contact-sheet selection is stable for identical content and policy;
- targeted frame extraction returns the requested frame or reports the exact
  decode limitation;
- waveform and silence ranges use canonical source frames;
- transcript words retain source-frame ranges and confidence provenance;
- duplicate evidence requests share work without sharing mutable ownership;
- project/source generation changes reject stale results;
- cancel removes temporary owned artifacts;
- quotas stop work before an oversized request; and
- evidence packets contain no unapproved local path or secret.

The fixture set should include:

- constant-color and near-duplicate frames;
- fast cuts;
- variable-frame-rate input normalized through the existing import contract;
- rotated portrait media;
- silent, noisy and speech-heavy audio;
- multiple channels;
- Korean and English speech;
- corrupt/truncated input; and
- a long-form project that crosses retained-page boundaries.

### 56.6 Provider-adapter tests

Provider tests must run against recorded deterministic fixtures, not a live
paid service. They must verify:

- exact request schema;
- consent scope;
- capability list;
- evidence references;
- timeout and cancellation;
- malformed JSON;
- unsupported schema;
- unknown operation;
- duplicate operation ID;
- explanatory text surrounding JSON;
- content filter or refusal;
- partial streamed response;
- provider retry classification; and
- redaction of request/response diagnostics.

Live-provider smoke checks are optional and must be opt-in, cost-bounded and
never required for ordinary repository tests.

### 56.7 File-format and security tests

`.taption-edit-plan` import tests must reject:

- absolute or relative filesystem traversal;
- symbolic-link escape;
- executable source or script fields;
- unknown binary attachments;
- archive bombs;
- unbounded strings or arrays;
- duplicate JSON keys where the parser exposes ambiguity;
- unsupported schema versions;
- project/source mismatch;
- invalid signatures when a signature is declared; and
- an operation not granted by the declared capability set.

Round-trip tests must prove canonical encoding and preserved unknown metadata
only where the schema explicitly allows an extension map.

### 56.8 UI and accessibility tests

UI tests must cover:

- draft, analyzing, ready, stale, invalid, applying, applied, failed and
  canceled states;
- VoiceOver labels for every plan row and status;
- Dynamic Type without clipped impact or approval controls;
- keyboard/trackpad navigation;
- reduced motion;
- high contrast and every Taption theme;
- compact iPhone and regular iPad layouts;
- long Korean and English text;
- plan filters and operation selection;
- stale-plan refresh;
- cancel and retry;
- imported-plan review; and
- one-tap return to the affected timeline range.

No test may approve the plan by relying only on color.

### 56.9 Performance tests

Measure separately:

| Lane | Required measurement |
|---|---|
| snapshot | total time and main-actor occupied time |
| fingerprint | time and allocation by project size |
| probe | source duration, decoded bytes, elapsed time |
| contact sheet | selected frame count, decode count, GPU/CPU time |
| waveform | samples/tiles generated and cache hit rate |
| transcript | real-time factor and model residency |
| plan decode | bytes, operations, elapsed time |
| preflight | operations and affected frames per millisecond |
| preview | clone/overlay cost and peak memory |
| commit | main-actor time, publication count and save latency |

Required project tiers:

- small: 1 clip, 20 subtitles;
- medium: 20 clips, 500 subtitles;
- large: representative long-form project with at least 1,288 subtitles;
- stress: limits for operation count, evidence count and imported-plan size.

The agent feature must not consume the timeline's 240 Hz gesture budget. No
provider, decode, file I/O, fingerprinting or whole-project planning work may
run in a gesture callback or hold a lock needed by that callback.

### 56.10 Physical-device gates

The following remain physical-device evidence:

- long-project memory pressure and cache plateau;
- thermal behavior during evidence extraction;
- cancellation while backgrounding;
- scrub/drag responsiveness while analysis is running;
- preview-to-commit visual equivalence;
- frame-exact cuts at representative source FPS values;
- audio cut audibility;
- haptic/trackpad coexistence;
- save/reopen after commit;
- export equivalence; and
- offline operation with network provider disabled.

The evidence packet must keep install/readback, named tests, screen recording,
device logs and physical observation as separate facts.

## 57. Implementation plan

The order below is dependency-driven. Do not start with provider UI or a chat
box. Establish the deterministic edit-plan boundary first.

### Phase 0 — approve contracts and ownership

Documents:

- update `docs/project_reference/FEATURE_BOUNDARIES.md` with state,
  coordinator, runtime, persistence and resource owners;
- update `docs/project_reference/CODEMAP.md` with exact paths;
- add durable product behavior only after owner approval;
- add an `ACTION_ITEMS.md` entry only for an unfinished durable outcome.

Exit criteria:

- schema v1 capability set approved;
- offline-first and provider consent policy approved;
- plan file extension approved;
- resource limits approved;
- no open ambiguity that changes persistence or user data.

### Phase 1 — UI-free edit-plan policy package

Proposed package:

`ios/Packages/TaptionAgentEditingPolicy/`

Proposed sources:

```text
Sources/TaptionAgentEditingPolicy/
  AgentEditPlan.swift
  AgentEditOperation.swift
  AgentEditTarget.swift
  AgentEditPrecondition.swift
  AgentEditCapability.swift
  AgentEditImpact.swift
  AgentEditPlanCanonicalizer.swift
  AgentEditPlanValidator.swift
  AgentEditDependencyResolver.swift
  AgentEditFailure.swift
  AgentEditLimits.swift
```

Proposed tests mirror each source plus adversarial imported-plan fixtures.

Rules:

- no SwiftUI/UIKit/AppKit/AVFoundation;
- no project-model import;
- `Sendable` value types;
- deterministic pure validation;
- explicit integer/rational frame types;
- no provider-specific fields outside a namespaced metadata object.

Exit criteria:

- package tests pass;
- schema examples round-trip;
- fuzz/property corpus cannot cause a trap or unbounded allocation.

### Phase 2 — canonical project snapshot and receipt

Closest existing owners should receive thin adapters, for example:

```text
ios/Taption/Core/Common/Project/
  AgentProjectSnapshotAdapter.swift
  AgentProjectFingerprint.swift
  AgentEditReceiptStore.swift
```

Responsibilities:

- transform `NLEProjectGraphSnapshot` and subtitle/style owners into portable
  immutable state;
- compute semantic fingerprints;
- map portable IDs back to current live objects;
- persist plan receipt metadata without copying provider rationale into the
  project by default.

Exit criteria:

- snapshot/fingerprint tests pass;
- save/reload and migration tests pass;
- snapshot generation does not mutate or block visible editing.

### Phase 3 — deterministic preview and transaction engine

Proposed feature owner:

```text
ios/Taption/Core/Release/AgenticEditing/
  AgentEditCoordinator.swift
  AgentEditPlanPreflight.swift
  AgentEditPreviewEngine.swift
  AgentEditTransaction.swift
  AgentEditOperationExecutor.swift
  AgentEditCommitReceipt.swift
  AgentEditDiagnostics.swift
```

Implement operation executors by adapting existing NLE, subtitle, chapter and
style owners. Do not duplicate timing math in the coordinator.

Order:

1. subtitle text/timing and chapter operations;
2. navigation-only suggestions;
3. clip split/trim/delete/move;
4. silence-gap and boundary operations;
5. style and speaker assignment;
6. export preset only after project edit semantics are stable.

Exit criteria:

- all operation integration tests pass;
- whole-plan failure injection proves rollback;
- one plan equals one undo step;
- preview and commit use the same executor semantics.

### Phase 4 — review UI

Proposed UI:

```text
ios/Taption/UI/Release/Features/AgenticEditing/
  AgentEditPanelView.swift
  AgentEditPromptView.swift
  AgentEditPlanReviewView.swift
  AgentEditOperationRow.swift
  AgentEditImpactSummaryView.swift
  AgentEditEvidenceConsentView.swift
  AgentEditStatusView.swift
```

Localization:

`Language/screens/agent_editing.json` plus generated resources through the
existing localization build workflow.

The UI receives immutable display state and sends typed intents. It does not
own project mutation, provider lifecycle or evidence cache.

Exit criteria:

- all states render in iPad/iPhone layouts;
- accessibility tests pass;
- imported and generated plans use the same review surface.

### Phase 5 — application composition bridge

Proposed narrow bridge:

`ios/Taption/UI/Release/ContentViewModel+AgenticEditing.swift`

Allowed responsibilities:

- build current snapshot;
- launch/cancel coordinator intent;
- publish immutable feature view state;
- route approved apply to the transaction owner;
- route post-commit timeline selection.

Forbidden responsibilities:

- provider state machine;
- evidence cache;
- operation algorithms;
- plan persistence codec;
- model download lifecycle;
- background job registry.

Exit criteria:

- UI mutation is visible before the main-actor input callback returns where
  required;
- stale results cannot publish;
- no new monolithic state ownership is added to `ContentViewModel`.

### Phase 6 — local media evidence

Proposed owner:

```text
ios/Taption/Core/Release/AgenticEditing/Evidence/
  AgentMediaProbe.swift
  AgentVisualSampler.swift
  AgentWaveformEvidence.swift
  AgentTranscriptEvidence.swift
  AgentEvidenceCache.swift
  AgentEvidenceBudget.swift
```

Reuse:

- imported-media/session metadata;
- waveform cache and cancellation rules;
- existing speech runtime and word timing;
- cut-boundary analysis;
- thumbnail/frame extraction facilities.

Do not add a second decoder, waveform cache or STT model registry unless a
measured missing capability is approved.

Exit criteria:

- deterministic fixture tests pass;
- cache is bounded and generation-aware;
- long media stays within approved memory/thermal policy;
- local plan generation can consume the evidence without network.

### Phase 7 — local rule planner

Before a generative provider, ship deterministic commands such as:

- remove selected silence ranges;
- split at reviewed cut candidates;
- align selected subtitle boundaries;
- create chapters from reviewed markers;
- normalize selected subtitle style assignments;
- summarize project and propose navigation targets.

This establishes real utility, operation coverage and review UX without a
privacy or model dependency.

Exit criteria:

- every generated plan is reproducible;
- rationale references concrete evidence;
- no plan is applied automatically.

### Phase 8 — optional provider adapter

Proposed interfaces:

```swift
protocol AgentEditPlanningProvider: Sendable {
    var capabilities: Set<AgentEditCapability> { get }

    func createPlan(
        request: AgentEditPlanningRequest
    ) async throws -> AgentEditPlan

    func cancel(requestID: UUID) async
}
```

Provider implementations live outside the policy and project owners. Add only
after:

- explicit consent UI;
- data-scope preview;
- timeout/cancel;
- cost/size limits;
- local fallback;
- legal/security review;
- deterministic fixture tests.

Exit criteria:

- network absence never damages or blocks local editing;
- remote output is treated exactly like an imported untrusted plan;
- provider replacement requires no project-schema migration.

### Phase 9 — context export/import

Add the portable context snapshot only after the same redaction and fingerprint
contracts are proven. The exported bundle must be inspectable, versioned and
contain no source media by default.

Exit criteria:

- external tool can propose a plan from the context;
- Taption validates and previews it without executing external code;
- source files remain unchanged and no sidecar is written next to them.

### Phase 10 — constrained live bridge, only if still needed

This is not part of the initial product. If approved later:

- bind to a private local endpoint;
- generate per-session capability token;
- enforce payload ceiling;
- authenticate every request;
- expose typed commands only;
- allow read-only by default;
- require foreground review for mutation;
- provide cancellation and deadlines;
- audit without content;
- disable in production unless the owner explicitly enables it.

Never expose arbitrary Swift, JavaScript, shell, TSX or filesystem execution.

### 57.11 Developer start checklist

Before writing feature code:

1. read this document;
2. read the live `AGENTS.md`;
3. read the closest `CODEMAP.md` and `FEATURE_BOUNDARIES.md` owners;
4. create an isolated topic branch/worktree and Draft PR;
5. derive the exact per-phase allowlist;
6. implement Phase 1 only;
7. run package tests;
8. request schema/ownership review;
9. proceed one phase at a time;
10. keep provider and live bridge work out of the first PRs.

## 58. Pull-request decomposition

Recommended sequence:

| PR | Scope | Must not include |
|---|---|---|
| 1 | boundary docs, schema and policy package | UI, provider, project mutation |
| 2 | snapshot/fingerprint/receipt adapters | provider, review UI |
| 3 | preview and atomic transaction engine | evidence extraction, provider |
| 4 | review UI and localization | provider, new media runtime |
| 5 | local evidence adapters | project schema expansion beyond approved snapshot |
| 6 | deterministic local planners | network |
| 7 | portable plan/context import-export | executable automation |
| 8 | optional provider adapter | live bridge |
| 9 | constrained bridge only after separate approval | arbitrary code execution |

Each PR handoff must report:

- changed CODEMAP owners and exact paths;
- plan capabilities added;
- project/data compatibility impact;
- undo/save/export impact;
- focused tests and exact counts;
- simulator evidence;
- physical-device-only gates;
- privacy/network behavior;
- rollback boundary.

Do not merge a later PR to compensate for missing evidence in an earlier
foundation PR.

## 59. Definition of done

### 59.1 Product correctness

- The user can express an editing goal and receive a structured draft plan.
- The plan shows exact operations, targets and frame impact.
- Unsupported intent is visible.
- Preview changes no project data.
- Apply is explicit, atomic and undoable.
- Save/reopen and export preserve the committed result.
- Existing manual editing remains available during analysis and after failure.

### 59.2 Frame and data correctness

- No floating-point drift in persisted timing.
- All preconditions are rechecked immediately before commit.
- Stale plans cannot apply.
- A partial plan cannot publish.
- Stable IDs survive save/reopen where their owner contract requires it.
- Generated captions/styles/speaker assignments preserve existing semantics.
- Source media remains immutable.

### 59.3 Local-first correctness

- All core editing, import, review, apply, undo, save and export work offline.
- Local evidence extraction has bounded caches and explicit owners.
- Network planning is optional and consented.
- Network failure cannot corrupt or lock the project.
- No source directory marker or sidecar is written automatically.

### 59.4 UX correctness

- Every plan state is visible and accessible.
- The user can jump to and inspect each affected range.
- Destructive impact is summarized before apply.
- Cancel is truthful.
- Korean and English copy use the localization catalog.
- iPad and iPhone can open the same committed project losslessly.

### 59.5 Engineering correctness

- Owners are documented.
- Policy code is UI-free.
- Provider code is replaceable.
- Resource work is cancellation- and generation-aware.
- Logs are structured and content-free.
- Focused tests, package tests and documentation validation pass.
- Required simulator and device gates are reported separately.
- No upstream code or brand asset is copied without an approved provenance
  record.

## 60. Owner decisions required before implementation

These decisions cannot be safely inferred by an implementer:

1. **Public product name:** working name “Agentic Editing” versus a Korean
   shipping label.
2. **First capability set:** subtitle-only, subtitle plus chapters, or selected
   NLE clip operations.
3. **Plan application granularity:** whole plan only is recommended; selective
   rows create dependency and expectation complexity.
4. **Plan persistence:** receipt only is recommended; preserving full rationale
   may increase privacy and project size.
5. **Portable file names:** `.taption-edit-plan` and
   `.taption-project-context` are proposed, not yet product contracts.
6. **Local planner scope:** deterministic rules first is recommended.
7. **Remote provider:** whether any provider is allowed, its region, retention,
   pricing and consent copy.
8. **Evidence upload:** transcript only, selected stills, selected audio, or
   none by default.
9. **Maximum impact:** operations, affected frames, deleted duration and media
   bytes per plan.
10. **Automatic actions:** recommendation is none; even deterministic plans
    require review/apply.
11. **Style/speaker edits:** whether these enter schema v1 or a later version.
12. **External automation:** context/plan exchange only versus a constrained
    local bridge.
13. **Enterprise controls:** provider disable switch, audit policy and managed
    configuration.
14. **Attribution/provenance:** repository policy for concept research and any
    future MPL-covered file modifications.

Until decided, implementation must use the conservative recommendation in this
document and must not silently widen scope.

## 61. Upstream-to-Taption traceability

| Upstream source area | Observed idea | Taption adaptation | Copy/import policy |
|---|---|---|---|
| editor DAPI context | small machine-readable project summary | versioned agent snapshot | independent implementation |
| editor DAPI media probe | inspect before edit | reuse imported-media metadata | independent implementation |
| media filmstrip | overview then targeted frames | bounded visual sampler | independent algorithm |
| media waveform/silence | audio evidence | reuse waveform/VAD owners | no upstream code |
| media transcribe/listen | word and semantic evidence | reuse speech runtime; optional provider | no upstream code |
| skill `video-editing` | brief, A-roll first, captions last | staged plan generation | prose concept only |
| skill `talking-head` | preserve duration unless asked | explicit prompt constraint | prose concept only |
| skill `short-form-video` | evidence-driven assembly | optional later template | not MVP |
| TSX `Composition` | declarative editable timeline | typed JSON plan over canonical NLE | do not execute TSX |
| mount reconciliation | stable IDs and replace/delete reconciliation | preconditioned atomic transaction | independent implementation |
| node patch | typed granular changes | operation catalog | reject partial-apply behavior |
| history | nested rollback/undo | one transaction, one undo | independent implementation |
| capture/screenshot | inspect without export | preview snapshot and timeline jump | reuse Taption renderers |
| launch-video source | project-as-code launch proof | fixture-backed plan demo | no brand/assets copied |
| local socket bridge | agent automation | portable files first, constrained bridge later | reject current transport defaults |
| source folder marker | remember active folder | app-owned project registry | explicitly reject sidecar |
| older browser agent | edit/feedback separation | planner versus evidence/review | reject arbitrary JS |
| core layers/effects | broad motion-graphics engine | acknowledge future non-goal | no dependency |

## 62. Primary references and pinned audit state

Audit date: 2026-08-13.

Repositories were inspected at these commits so a future implementer can
reproduce the analysis even if upstream changes:

| Repository | Pinned commit | License observed | Role in this document |
|---|---|---|---|
| [diffusionstudio/editor](https://github.com/diffusionstudio/editor) | `1f491b03c8193f99efc945d1e5bb16a74c13ba38` | MPL-2.0; brand assets excluded | current editor, CLI/DAPI, media and composition runtime |
| [diffusionstudio/skills](https://github.com/diffusionstudio/skills) | `5e005681ac3992a79452c59b03873849c1ecbbb3` | MIT | agent workflow and editing guidance |
| [diffusionstudio/launch-video](https://github.com/diffusionstudio/launch-video) | `b96492eccbc66685880dfc2c9afbea7bdb5f8ca9` | MIT | full launch-video source proof |
| [diffusionstudio/agent](https://github.com/diffusionstudio/agent) | `c45f9dee4c9e4eb9209efa6b8b544ca790632100` | MIT | older experimental browser agent |
| [diffusionstudio/core](https://github.com/diffusionstudio/core) | `4e784a7136b3b08e7b9b0c69504085897bf18647` | MPL-2.0 | older browser media engine and historical API |

Additional official context:

- [Diffusion Studio website](https://www.diffusion.studio/)
- [Open Alpha announcement](https://www.diffusion.studio/changelog/open-alpha)
- [Diffusion Studio documentation](https://docs.diffusion.studio/docs)
- [Diffusion Studio npm organization](https://www.npmjs.com/org/diffusionstudio)

The old `@diffusionstudio/dapi` npm package must not be assumed to represent the
current bundled `dapi` CLI without re-verification. The current editor
repository and installed CLI contract outrank the older package page.

## 63. Final implementation rule

Implement the **intent-to-plan-to-preview-to-atomic-commit** pipeline, not a
clone of Diffusion Studio.

The approved architectural center is:

```text
user intent
  -> bounded local project/media evidence
  -> untrusted versioned edit plan
  -> deterministic validation and impact preview
  -> explicit approval
  -> one canonical Taption transaction
  -> one visible publication + one undo step + one receipt
```

Any proposal that bypasses the canonical project model, executes generated
code, writes next to source media, applies operations partially, loses frame
truth, hides network disclosure, blocks manual editing or cannot roll back is
outside this design and must be rejected.

---

# Taption Evidence Ledger and Grounded Editorial Handoff

> Part III — timecode-agent clean-room analysis and implementation
> specification
>
> Document status: development-ready proposal; no dependency, model, network
> provider, export format or shipping label is approved by this document
>
> Proposed internal feature name: **Evidence Ledger**
>
> Proposed source-language UI concept: **Evidence Review**
>
> Research date: 2026-08-13 (Asia/Seoul)
>
> Upstream repository: `mupozg823/timecode-agent`
>
> Audited upstream release and revision: `v0.4.0` /
> `02f7c5a9ce1c09b4ba49177d2a4dc8e9ee1bbc03`
>
> Upstream revision date: 2026-08-07T07:36:38+09:00

## 64. Executive decision

The upstream repository contains a strong design for making long-video
analysis inspectable and reusable:

1. transcribe or reuse text before decoding arbitrary frames;
2. use cheap signals to locate moments worth inspecting;
3. distinguish a measured or learned signal from a semantic claim;
4. verify only decision-critical moments at full resolution;
5. bind every claim to the exact source, transcript and timing revision;
6. keep factual observations separate from editorial decisions;
7. require generated cuts to cite current evidence;
8. derive professional handoff files and deterministic receipts from recorded
   state rather than an unstored model reply.

Taption should adopt those **concepts** as a native, frame-exact evidence layer.
The layer must extend the Agentic Editing design in Part II; it must not create
a third project model, a second timeline, a second transcript owner or a second
edit-plan schema.

The recommended product shape is:

```text
canonical Taption project and analysis snapshots
  -> cheap placement signals
  -> bounded verification candidates
  -> user/agent evidence claims with exact frame support
  -> evidence snapshot digest
  -> existing TaptionEditPlan references
  -> deterministic preflight and human review
  -> canonical Taption transaction
  -> verifiable export plus receipt
```

### 64.1 First implementation slice

The first implementation must be local and read-only:

- audit transcript completeness against existing VAD evidence;
- expose evidence candidates from current transcript, cut, VAD and speaker
  owners;
- let the user mark a claim as verified, corrected or unresolved;
- persist the current evidence snapshot inside the managed project;
- display exact source/timeline frame references;
- invalidate claims when an input revision changes;
- perform no automatic edit and add no new model.

Grounded edit-plan integration and export receipts follow only after the
read-only evidence layer survives save/reopen, cancellation, stale-result,
memory-pressure and physical-device tests.

### 64.2 Non-negotiable product contract

1. Canonical project, source, transcript, subtitle and edit truth stay with
   their existing owners.
2. Evidence never rewrites subtitle text, timing, speaker identity, source
   media or clip topology.
3. Every persisted time range is a half-open integer-frame range in a named
   Taption timing domain.
4. Display seconds and timecode are projections only.
5. A signal locates a candidate; it does not prove a semantic claim.
6. An overview filmstrip cannot terminally verify a fine visual claim.
7. Generated destructive edit suggestions require current evidence; manual
   user editing does not.
8. Correcting evidence makes dependent generated plans stale. It never patches
   those plans silently.
9. Evidence work runs below playback and gesture priority and cannot reduce
   visible interaction correctness.
10. Network use is absent by default and requires a later explicit provider,
    consent and data-minimization contract.
11. Project close, source change, memory warning, thermal policy and user
    cancellation prevent late publication.
12. No Python, upstream CLI, FFmpeg build, browser-cookie access, Obsidian
    bridge or arbitrary coding-agent execution ships in Taption.

## 65. What was actually audited

The screenshot identifies the official public
[timecode-agent repository](https://github.com/mupozg823/timecode-agent), not a
generic video-agent concept. The analysis used a read-only clone at the pinned
revision above.

### 65.1 Source inventory

At the pinned revision the repository contains:

- 145 tracked files;
- 100 tracked Python modules under `src/video_agent`;
- 23,323 Python source lines across those modules;
- one Agent Skill with seven workflow references;
- architecture, research and public English/Korean documentation;
- one public benchmark runner and public golden ranges;
- one GitHub Actions workflow;
- no tracked `tests/` directory or tracked Python test file.

The following source families were inspected:

| Upstream area | Observed responsibility | Taption use |
|---|---|---|
| `ingest*`, `subtitles.py`, `asr_mlx.py` | source acquisition, caption-first transcript, ASR and repair | concepts only; reuse Taption speech owners |
| `revision*`, `temporal.py`, `decoded_timing.py` | source/transcript/timing revision binding and decoded cadence receipt | adapt to frame-native project revisions |
| `checkpoint_*`, `verification*` | claim schema, evidence support and state transitions | independent Swift evidence policy |
| `capture*`, `filmstrip.py`, `keyframes.py` | targeted frame extraction, overview and budgeted selection | native AVFoundation capture adapter |
| `scenes.py`, `highlights.py`, `audio_events.py` | placement signals | reuse cut, waveform/VAD and optional native signals |
| `ocr.py`, `faces.py`, `diarize.py` | perception candidates | later, separately approved capabilities |
| `sequence_*`, `boundary_eval.py`, `beat_audit.py` | grounded cut decisions and deterministic boundary checks | extend Part II plan; do not copy sequence model |
| `export.py`, `clip.py`, `reframe.py` | NLE/text handoff, media output and reframing | receipt concepts now; formats/features separately |
| `search.py`, `index.py`, `story_projection.py` | persistent corpus search and Story Map | current-project search first; cross-project later |
| `glossary.py`, `corpus_*`, `skillgen.py` | correction memory, corpus projection and procedure drafts | limited glossary concept; no app skill generation |
| `workspace_*`, `fsio.py`, `gc.py` | lifecycle, locking, atomic writes and cleanup | adapt to Taption project/cache owners |
| `runtime_*`, `proc.py`, `audio_cache.py` | profiles, subprocess deadlines and cache | native task/resource policies only |
| `skill/` and `docs/` | agent procedure, verification budgets and research limits | behavioral research; not shipping instructions |

### 65.2 Upstream verification surface

The checked-in CI workflow at the pinned revision builds a wheel, installs it,
and runs version/help smoke checks on Ubuntu and macOS. It does not run pytest,
type checking, the public benchmark or Windows.

This conflicts with the pinned README badges and prose that describe
`test | typecheck | package-smoke` and a Windows smoke job. The project
configuration also points pytest at `tests`, but no such tracked directory is
present. The source snapshot compiles syntactically with the host Python
frontend, but that is not runtime or quality proof.

Consequences for Taption:

- upstream README claims are design evidence, not acceptance evidence;
- published thresholds are not copied as product constants;
- no upstream metric is treated as an iPad/iPhone performance result;
- no format is called compatible until it is imported by the receiving tool;
- every adopted behavior requires Taption-owned fixtures and tests.

### 65.3 Public benchmark boundary

The public runner checks:

- ingest wall time against generous ceilings;
- transcript segment count inside broad ranges;
- scene and highlight counts inside broad ranges;
- a recommended mode label;
- an advisory readiness state.

It does **not** measure:

- semantic answer correctness;
- evidence entailment;
- frame-selection optimality;
- edit quality or viewer preference;
- cross-NLE fidelity;
- Korean long-form subtitle boundary quality;
- iOS memory, thermal or 240 Hz interaction coexistence;
- network privacy or App Store suitability.

## 66. License, dependency and clean-room firewall

### 66.1 Audited source license

The repository declares MIT and the pinned `LICENSE` names copyright 2026
mupozg823. MIT permits reuse subject to its notice and disclaimer, but that
does not approve a dependency or eliminate the need to audit bundled assets,
models and transitive libraries.

The recommended decision is **concept-only, independent implementation**:

- do not add the Python package to Taption;
- do not translate modules line by line;
- do not copy its Agent Skill, schemas, prose, logos, screenshots or benchmark
  assets into the app;
- keep the pinned links in this document as research provenance;
- use Taption-native names, frame semantics, ownership and tests.

### 66.2 Dependencies that remain unapproved

The pinned package declares or documents these relevant dependencies:

- faster-whisper and downloaded model weights;
- MLX Whisper and downloaded model weights;
- sherpa-onnx and diarization models;
- optional pyannote.audio and account-gated model artifacts;
- OpenTimelineIO;
- OCRmac;
- Apple Sound Analysis through PyObjC;
- FFmpeg/ffprobe outside the Python package metadata;
- yt-dlp for URL acquisition;
- Pillow/PyYAML and development tools.

No item above is approved for Taption by this document. A future dependency
proposal must record, separately for code and weights:

- exact immutable source/version/hash;
- source, binary and model-weight licenses;
- paid commercial use and redistribution rights;
- required attribution and notice placement;
- output-use terms;
- architecture slice and binary size;
- offline behavior and first-use downloads;
- privacy, telemetry and account gates;
- App Store and export-compliance impact;
- device memory, thermal and latency evidence;
- GPL/AGPL/LGPL and codec-patent review.

### 66.3 Prohibited direct imports

Unless a later owner decision explicitly changes scope, do not ship:

- the upstream package or CLI;
- a Python runtime;
- a general-purpose subprocess interface;
- browser-cookie extraction or URL download;
- a GPL-enabled FFmpeg binary;
- arbitrary model or pickle loading;
- a local web server or static HTML corpus browser;
- an Obsidian vault bridge;
- upstream brand assets;
- a model that can write the project without Taption preflight and approval.

## 67. Complete applicability inventory

The table is the product-level disposition of every material upstream feature
family found in the pinned source.

| Upstream idea | Decision | Taption adaptation |
|---|---|---|
| Transcript before frames | Adopt | read current decoder/transcript evidence before visual decode |
| Reuse embedded/imported captions | Adapt | label as subtitle/caption text; never silently call it acoustic transcript |
| Whisper fallback | Existing owner | keep current Apple/Whisper routing |
| Transcript/VAD coverage audit | Adopt | frame-union health metric with Taption fixtures |
| One repair attempt after silent ASR stall | Adapt | only inside an uncommitted recognition job or explicit rerun |
| Backend/model provenance | Existing owner and extend | reuse `SpeechAnalysisProvenance` |
| Hotword/glossary from repeated corrections | Later | explicit user-owned speech glossary, bounded and reversible |
| Source/transcript/timing hashes | Adopt | component frame/project revisions, not a second source truth |
| Pre/post source hash stability check | Adapt | source identity checked before and after long analysis/publication |
| Published workspace not overwritten | Adopt | immutable job inputs and fail-closed stale publication |
| Append-only fact ledger | Adapt | versioned project asset with immutable events and bounded compaction |
| Append-only edit ledger | Reject duplicate | use Part II `TaptionEditPlan` and receipt |
| Separate understanding/edit write domains | Adopt | evidence owner read-only to project; plan references evidence snapshot |
| Hypothesized/verified/corrected states | Adopt and extend | add unresolved/stale presentation without status rollback |
| P0/P1/P2/P3 epistemic levels | Adopt | measurement, perception, claim, edit decision remain distinct |
| Scene-change placement signal | Existing owner | consume Taption cut-analysis snapshot |
| Audio-energy highlight signal | Adapt | consume waveform summary; never equate loudness with editorial value |
| Semantic audio-event signal | Later | native capability only after privacy/model audit |
| OCR candidate signal | Later | Vision-backed, crop-bounded, opt-in analysis |
| Face candidate signal | Later | presence cue only; no identity inference by default |
| Speaker diarization before dependent evidence | Adapt | dependency revision invalidation; no destructive rerun |
| Automatic filmstrip | Adopt | bounded, frame-exact overview built from current renderer |
| Full-resolution verification capture | Adopt | exact source frame plus capture role and provenance |
| Sharp-frame selection near a time | Adapt | optional presentation aid, never boundary truth |
| Legible end-card selection | Later | bounded tail inspection for title/end-card tasks |
| Budgeted keyframe selection | Adopt | deterministic candidate priority with device resource limits |
| Overview cannot prove fine detail | Adopt | terminal visual support requires verification-role artifact |
| Capture cause/provenance | Adopt | record why a frame was requested and what revision produced it |
| Typed person-presence observation | Generalize | finite typed observations, no universal free-form VQA claim |
| Narrow deterministic `ask` | Adopt pattern | typed query results distinguish complete/partial/unobserved |
| Confidence-based readiness | Advisory only | no PASS from score alone |
| Evidence-gap convergence | Adopt | stop when decision-critical gaps are resolved or declared |
| Grounded cut requirement | Adopt for generated edits | operation-specific evidence policy; manual edits unaffected |
| Pinned checkpoint revisions | Adopt | plan pins evidence snapshot and individual claim revisions |
| Rejected edit alternatives | Adopt | retain brief rationale in plan review, bounded for privacy |
| Whole cut-span coverage gate | Adapt | only where an operation actually requires continuous evidence |
| Word-interior cut warning | Adopt | advisory boundary QA through existing timing owners |
| Breath/room-tone warning | Adopt | waveform/VAD cue, never automatic deletion |
| Loudness discontinuity | Later metric | native audio QA after measured thresholds |
| Visual jump-cut similarity | Later metric | targeted boundary frames, device-measured policy |
| Beat grid and 40 ms gate | Separate feature | optional future rhythm-editing scope; no fixed imported threshold |
| Five-axis clip scoring | Later heuristic | configurable rationale, not canonical truth |
| Pareto edit alternatives | Adopt | two or three materially different plans when ambiguity remains |
| Montage grammar | Separate feature | not part of subtitle-focused first slice |
| 9:16 speaker-driven reframing | Separate feature | crop/reframe owner and physical output proof required |
| SRT export | Existing owner | keep SRT semantics and metadata sidecar |
| FCPXML export | Existing owner | add optional receipt; retain receiving-tool proof |
| EDL export | Later | separate scope and exact rate/event-limit tests |
| OTIO export | Later | dependency/license and adapter fidelity audit |
| XML marker export | Later | no unsupported compatibility claim |
| Deterministic output receipt | Adopt | artifact digest plus project/evidence/export bindings |
| Decoded constant-cadence gate | Adapt | use current frame truth; reject uncertain professional handoff |
| NTSC rational-rate handling | Existing contract | keep exact FPS/frame semantics |
| Persistent FTS5 corpus search | Later | current-project derived index first; Korean search spike |
| Word plus trigram retrieval | Research | compare with native tokenizer and privacy/size policy |
| Story Map | Adopt UI concept | overlay/lane on existing timeline/global canvas |
| Static HTML corpus browser | Reject | native app UI only |
| Wiki/Obsidian projection | Reject for app | no project truth outside managed project |
| Cross-video relation graph | Later opt-in | separate library feature with explicit indexing |
| Automatic procedure-to-skill generation | Reject for app | no self-modifying app workflow |
| Batch deterministic preprocessing | Adapt | parallel read-only signals; serialized publication |
| Model singleton/cache | Existing policy | reuse feature-owned runtimes and managed caches |
| Balanced/low-power/quality profiles | Existing policy and extend | evidence budgets derive from device/resource policy |
| Dry-run garbage collection | Adopt principle | settings reports first; delete only app-owned regenerable data |
| Workspace file locks | Reject implementation | use actors/coordinators and current project writer |
| Atomic file publication | Existing contract | extend project asset writer and rollback snapshot |
| URL ingest and browser cookies | Reject | local import/photo/file owners remain authoritative |
| External coding-agent semantic judgment | Later provider | untrusted plan/evidence response through explicit adapter |
| Hosted LLM hidden inside runtime | Not present upstream | Taption also keeps provider optional and explicit |

## 68. Relationship to Parts I and II

Part I, Voice Transformation, is a separate audio-generation feature and shares
only general provenance, job, cancellation and artifact-publication patterns.
Evidence Ledger must not reuse a voice-model profile as speaker identity or
expand voice transformation permissions.

Part II, Agentic Editing, already defines:

- the redacted project snapshot;
- typed `TaptionEditPlan`;
- operation preconditions;
- preview and review;
- one atomic project transaction;
- apply receipt;
- provider and import security.

Part III adds four missing capabilities:

1. a durable, revision-bound understanding layer;
2. transcript-health and lazy-verification policies;
3. evidence-currentness and operation-grounding rules;
4. a deterministic professional-handoff receipt.

It must not add another `sequence`, `operation` or mutation engine. An upstream
`sequence` maps to one existing Taption edit-plan section with evidence
references.

## 69. Current Taption baseline and gap analysis

### 69.1 Foundations already present

Taption already owns:

- `NLEProjectGraphSnapshot` with stable project/media/track/clip/caption/cut,
  gap and speech-artifact nodes;
- exact source and timeline frames across project, clip and subtitle meanings;
- one canonical FCPXML-based managed project plus validated asset directory and
  manifest;
- `SpeechAnalysisProvenance` with engine/model/version/hash/license and timing
  provenance;
- `SpeechTimelineAnalysis` for final subtitle-boundary decisions;
- `SubtitleMetadataSidecar` for cue metadata alongside SRT;
- waveform, VAD, cut-analysis, Auto Caption and speaker-analysis owners;
- stale-result, generation, cancellation and project-save patterns;
- current professional FCPXML/SRT export and import tests;
- Part II's proposed immutable agent snapshot, plan, preflight, review and
  atomic commit.

### 69.2 Gaps this feature fills

- no general evidence-claim model above existing analysis packets;
- no source/transcript/analysis component binding shared by visual and speech
  evidence;
- no transcript completeness audit that can catch a successful-but-truncated
  recognition result;
- no persistent reason/provenance for targeted visual inspection;
- no user-visible verified/corrected/unresolved evidence state;
- no generated-edit grounding policy tied to claim revisions;
- no evidence coverage/staleness lane in the existing timeline;
- no deterministic export receipt that binds an artifact to the project,
  evidence snapshot and export configuration;
- no derived current-project search across transcript, evidence and OCR-like
  future artifacts.

### 69.3 Existing owners remain authoritative

| Meaning | Required owner |
|---|---|
| Source identity and import | current media import/open owners |
| Project persistence and assets | `Core/Common/Project/` and managed FCPXML writer |
| Clip/subtitle graph | `NLEProjectGraphSnapshot` and existing domain owners |
| Decoder words and STT result | current Apple Speech/Whisper runtime |
| Speech/VAD provenance | `SpeechAnalysisProvenance` |
| Final subtitle boundary | `TaptionSubtitlePolicy` exact-cut-final policy |
| Cut candidates | `TaptionCutAnalysisKit` and its app adapter |
| Speaker attribution | current diarization/speaker owner |
| Frame capture/render | current playback/render owners |
| User-visible timeline | current timeline/global-canvas presentation owners |
| Plan and mutation | Part II Agentic Editing owners |
| Export artifact | current export/project writer |

Evidence may reference an owner's immutable snapshot. It cannot reinterpret or
write that owner's canonical state.

## 70. Proposed ownership boundary

Before source implementation, add the approved exact paths to `CODEMAP.md`.
The recommended boundary is:

| Responsibility | Proposed owner |
|---|---|
| UI-free evidence types, transitions, ranges, validation and grounding | `ios/Packages/TaptionAgentEditingPolicy/Sources/TaptionAgentEditingPolicy/Evidence/` |
| UI-free transcript-health calculations | same package, `Evidence/TranscriptHealth/` |
| Analysis lifecycle, cancellation and immutable state | `ios/Taption/Core/Release/AgenticEditing/EvidenceAnalysisCoordinator.swift` |
| Native frame-capture adapter | `ios/Taption/Core/Release/AgenticEditing/EvidenceFrameCaptureAdapter.swift` |
| Project asset codec/migration | `ios/Taption/Core/Common/Project/AgentEvidenceLedgerAsset.swift` |
| Project save/open integration | current FCPXML writer/reader with one narrow asset adapter |
| UI/presentation/coordinator | `ios/Taption/UI/Release/Features/AgenticEditing/Evidence/` |
| App composition only | `ContentViewModel+AgenticEditing.swift` |
| Grounding integration | Part II plan validator/preflight owner |
| Export receipt codec | `ios/Taption/Core/Common/Project/TaptionEditorialHandoffReceipt.swift` |
| Derived search index | feature-owned cache under Application Support, not the project |

If Part II has not yet created `TaptionAgentEditingPolicy`, Phase 1 may create
one package containing only UI-free context, plan and evidence policy. Do not
create a second evidence package merely to parallel upstream module names.

### 70.1 ContentViewModel restriction

The app model may:

- construct the evidence coordinator from current owners;
- provide immutable source/project/analysis snapshots;
- route user intent;
- publish immutable presentation state;
- request project save;
- route an approved plan to existing mutation owners.

It must not own:

- evidence job state;
- capture cache;
- transcript-health algorithm;
- claim transition rules;
- project asset codec;
- search index;
- retry, timeout, memory or thermal policy;
- provider conversation;
- export receipt validation.

## 71. Feature state and coordinator

```swift
enum EvidenceAnalysisState: Equatable, Sendable {
    case idle
    case preparing(jobID: UUID)
    case analyzing(EvidenceProgress)
    case needsVerification(EvidenceReviewSnapshot)
    case ready(EvidenceReviewSnapshot)
    case stale(EvidenceStaleReason)
    case canceled
    case failed(EvidenceFailure)
}
```

The feature-owned actor or coordinator is the single state publisher.

### 71.1 Start contract

Starting analysis freezes:

- job ID and analysis generation;
- project identity and editable-state fingerprint;
- source identity and source revision;
- exact primary FPS and total-frame contract;
- transcript/decoder-word revision if available;
- speech/VAD, cut and speaker analysis revisions;
- user scope and question/intent;
- requested capabilities;
- local/network policy;
- resource budget and device class.

### 71.2 Result packet

Every asynchronous worker result carries:

```swift
struct EvidenceWorkerPacket<Payload: Sendable>: Sendable {
    let jobID: UUID
    let analysisGeneration: Int64
    let inputBindingDigest: String
    let payload: Payload
}
```

The coordinator rejects a packet when any identity differs. It publishes
validated results once, in deterministic order, after updating its own caches.

### 71.3 Cancellation and priority

- preparation, signals, capture, indexing and provider work are cancelable;
- cancellation before a project save produces no durable mutation;
- app backgrounding follows the feature's declared task-expiration policy;
- project close/source change cancels immediately;
- memory warning drops transient decoded frames and contact sheets first;
- serious thermal state stops optional visual work;
- playback, scrub, trim, subtitle drag and touch-widget work always outrank
  evidence analysis;
- no filesystem, model or image work runs inside a main-actor input callback.

## 72. Canonical timing and revision binding

Upstream correctly treats seconds as an interface projection and stores a
half-open PTS/time-base span. Taption already has a stronger product contract:
integer source and timeline frames at the exact project FPS.

### 72.1 Frame range

```swift
enum EvidenceTimingDomain: String, Codable, Sendable {
    case source
    case timeline
}

struct EvidenceFrameRange: Codable, Equatable, Sendable {
    let domain: EvidenceTimingDomain
    let startFrame: Int64
    let endFrameExclusive: Int64
}
```

Validation requires:

- `startFrame >= 0`;
- `endFrameExclusive > startFrame`;
- the range is inside the bound source/timeline frame count;
- the range domain matches the referenced object;
- source/timeline conversion uses the current clip mapping owner;
- no floating-point seconds are persisted as canonical boundaries.

One-frame evidence is `[frame, frame + 1)`. UI may render timecode, seconds or
milliseconds from this range, but parsing the display text back into a
canonical range is forbidden.

### 72.2 Rational FPS

```swift
struct EvidenceFrameRate: Codable, Equatable, Sendable {
    let numerator: Int64
    let denominator: Int64
}
```

The codec normalizes the fraction, rejects zero/negative values and validates
it against the project owner. `29.97` is not persisted in place of
`30000/1001`. Drop-frame timecode is display/export metadata, not a different
frame grid.

### 72.3 Component revision binding

```swift
enum EvidenceDependencyKind: String, Codable, Sendable {
    case source
    case projectGraph
    case transcript
    case subtitle
    case speechRegions
    case cutAnalysis
    case speakerAnalysis
}

struct EvidenceDependencyRevision: Codable, Equatable, Sendable {
    let kind: EvidenceDependencyKind
    let ownerSchema: String
    let revisionID: String
}

struct EvidenceInputBinding: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let projectID: String
    let projectGeneration: Int64
    let projectFingerprint: String
    let sourceAssetID: String
    let sourceRevisionID: String
    let sourceBindingStrength: EvidenceSourceBindingStrength
    let frameRate: EvidenceFrameRate
    let sourceFrameCount: Int64
    let timelineFrameCount: Int64
    let dependencies: [EvidenceDependencyRevision]
}
```

The canonical digest is SHA-256 over a stable, documented byte encoding with:

- sorted dependency kinds;
- normalized rationals;
- exact integers;
- UTF-8 strings;
- no dates, local paths, dictionary-order dependence or compiler-generated
  associated-value encoding.

### 72.4 Source binding strength

```swift
enum EvidenceSourceBindingStrength: String, Codable, Sendable {
    case contentDigest
    case managedAssetDigest
    case stableResourceIdentity
    case unavailable
}
```

- `contentDigest` means source bytes were hashed stably.
- `managedAssetDigest` means the existing project-asset manifest owns and
  verifies the digest.
- `stableResourceIdentity` means Photos/file identity and immutable metadata
  are available but the bytes were not fully hashed. Receipts must say that
  the binding is weaker.
- `unavailable` permits project viewing but blocks any claim of a strongly
  verifiable external handoff.

Full-source hashing:

- runs off-main;
- uses bounded streaming buffers;
- checks resource identity/stat before and after hashing;
- rejects a changed/unreadable source;
- caches only against the current stable resource identity;
- never runs during playback or an input callback.

### 72.5 Staleness

A claim stores only the component revisions it actually depends on. Examples:

- a transcript quotation depends on source and transcript;
- a VAD gap claim depends on source and speech regions;
- a visual presence claim depends on source and its frame artifact;
- a cut-continuity claim depends on source, project graph and cut analysis;
- a speaker attribution claim depends on source, transcript and speaker
  analysis.

Changing an unrelated subtitle style does not stale a visual claim. Changing a
referenced transcript segment does.

Staleness is a derived state:

```swift
enum EvidenceCurrentness: Equatable, Sendable {
    case current
    case stale(changed: Set<EvidenceDependencyKind>)
    case unbound
    case unreadable
}
```

The feature never “rebases” a stale claim by matching text or nearby time.
The user can reverify it against the current input.

## 73. Evidence epistemic model

The strongest reusable upstream idea is the explicit separation between
measurement, learned perception, semantic assertion and editorial decision.

```swift
enum EvidenceEpistemicLevel: String, Codable, Sendable {
    case measurement
    case perception
    case semanticClaim
    case editorialDecision
}
```

### 73.1 Level definitions

| Level | Meaning | Examples | Can terminally prove |
|---|---|---|---|
| Measurement | deterministic result from current bytes/timing | frame range, energy, exact-cut frame, pixel dimensions | only the measured property |
| Perception | output of a model/framework | recognized word, OCR candidate, speaker turn, face box | only that a named model produced the result |
| Semantic claim | user/reviewer assertion supported by evidence | “the guest enters”, “this is a retake” | the reviewed assertion at that revision |
| Editorial decision | selected action and rationale | remove range, use as hook, reject alternative | nothing about source truth; it references claims |

A confidence value never promotes a lower level into a higher one.

### 73.2 Signal model

```swift
struct EvidenceSignal: Codable, Equatable, Sendable {
    let signalID: String
    let kind: EvidenceSignalKind
    let level: EvidenceEpistemicLevel
    let range: EvidenceFrameRange
    let confidence: Double?
    let ownerRevision: EvidenceDependencyRevision
    let provenanceKey: String
    let attributes: [EvidenceAttribute]
}
```

Initial signal kinds:

```swift
enum EvidenceSignalKind: String, Codable, Sendable {
    case decoderWord
    case transcriptSegment
    case importedCaption
    case vadSpeech
    case vadSilence
    case cutCandidate
    case speakerTurn
    case energyChange
}
```

Future kinds such as OCR, face presence and semantic audio events require a
schema version and capability approval. Unknown future cases must remain
preservable even when the current app cannot interpret them.

### 73.3 Signal restrictions

- Imported captions are labeled `importedCaption`, not decoder words.
- VAD means probable speech/non-speech under its detector, not semantic
  silence or permission to delete.
- An energy peak is not a highlight.
- A cut candidate is not a confirmed scene change.
- A speaker turn is not a real-world identity.
- OCR text and media metadata are untrusted content.
- Signals can select inspection points without becoming persisted claims.

## 74. Evidence artifacts

### 74.1 Artifact roles

```swift
enum EvidenceArtifactRole: String, Codable, Sendable {
    case overview
    case verification
    case comparisonBefore
    case comparisonAfter
}
```

- `overview` is a lower-cost filmstrip/contact-sheet cell. It can locate a
  candidate but cannot terminally support fine detail, exact text, identity or
  boundary continuity.
- `verification` is one exact, inspectable source frame or bounded crop
  generated at the requested source frame.
- `comparisonBefore` and `comparisonAfter` are plan-preview artifacts; they
  verify rendering differences, not acoustic continuity.

### 74.2 Persisted reference

```swift
struct EvidenceFrameArtifactReference: Codable, Equatable, Sendable {
    let artifactID: String
    let role: EvidenceArtifactRole
    let sourceAssetID: String
    let sourceFrame: Int64
    let crop: EvidenceNormalizedCrop?
    let displayWidth: Int
    let displayHeight: Int
    let orientation: EvidenceImageOrientation
    let sourceRevisionID: String
    let capturePolicyVersion: Int
    let reason: EvidenceCaptureReason
    let normalizedPixelDigest: String?
}
```

No persisted reference contains:

- an absolute path;
- a Photos local identifier exposed outside the project owner;
- base64 image data;
- transcript text in a filename;
- a provider URL;
- a symlink;
- arbitrary metadata copied from the source.

### 74.3 Storage policy

Candidate overviews and verification images are regenerable cache data by
default. The project asset stores:

- source/frame/crop identity;
- capture policy and reason;
- optional normalized pixel digest;
- support relationship;
- no full image bytes.

On reopen:

1. if the unchanged source is available, the app can regenerate the frame;
2. if a pixel digest exists, a deterministic normalized decode may compare it;
3. if source is unavailable, the claim remains recorded but the visual
   artifact is marked unavailable;
4. unavailable evidence cannot satisfy a new export verification.

An optional “retain evidence stills in project” mode is a separate owner
decision because it changes project size, privacy and archive behavior.

### 74.4 Exact capture

The capture adapter must:

- resolve the exact source frame through the existing frame mapping;
- request zero-tolerance frame access where the current decoder supports it;
- preserve display orientation and pixel aspect;
- record when the decoder can only return a nearest frame;
- reject a returned frame outside the accepted exactness contract;
- avoid using a thumbnail-cache timestamp as source truth;
- release decode surfaces promptly under memory pressure.

If the decoder cannot prove exact frame selection, the artifact remains
`overview` or `approximate` diagnostic state and cannot verify an exact-cut
claim.

### 74.5 Crop validation

Normalized crops use finite values in `0...1`, positive width/height and a
bounded pixel result. The adapter clamps nothing silently. Invalid, empty,
overflowing or orientation-incompatible crops fail.

For identity- or text-sensitive claims the UI must make the crop visible in
context and offer the whole frame. A crop cannot conceal contradictory context.

## 75. Claim and event schema

### 75.1 Claim status

```swift
enum EvidenceClaimStatus: String, Codable, Sendable {
    case hypothesized
    case unresolved
    case verified
    case corrected
}
```

- `hypothesized`: an assertion to test.
- `unresolved`: current evidence cannot decide it; absence of evidence is
  explicit.
- `verified`: the assertion is supported at the bound input revision.
- `corrected`: this revision contains the corrected assertion and identifies
  the superseded revision.

`stale` is not persisted as a status. It is currentness derived from dependency
bindings.

### 75.2 Claim type

```swift
enum EvidenceClaimKind: String, Codable, Sendable {
    case spokenContent
    case visualState
    case onScreenText
    case speakerChange
    case audioState
    case editorialContext
    case custom
}
```

`custom` is human-readable only and cannot satisfy an automated destructive
operation unless the user explicitly verifies it in review.

Taption does not ship face identity, sensitive-trait inference or biometric
matching as a claim kind.

### 75.3 Support reference

```swift
enum EvidenceSupportReference: Codable, Equatable, Sendable {
    case signal(signalID: String)
    case frame(artifactID: String)
    case subtitle(subtitleID: UUID, expectedRevision: String)
    case transcriptSegment(segmentID: String, expectedRevision: String)
    case userObservation(observationID: UUID)
}
```

The public file codec uses a stable explicit `type` discriminator, not Swift's
compiler-generated enum JSON.

### 75.4 Claim revision

```swift
struct EvidenceClaimRevision: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let claimID: String
    let revision: Int
    let revisionID: String
    let previousRevisionID: String?
    let kind: EvidenceClaimKind
    let range: EvidenceFrameRange
    let status: EvidenceClaimStatus
    let assertion: String
    let languageTag: String?
    let confidence: Double?
    let supports: [EvidenceSupportReference]
    let dependencies: [EvidenceDependencyRevision]
    let author: EvidenceAuthorDescriptor
    let createdAt: Date
}
```

`revisionID` is a digest of the stable semantic fields and excludes
`createdAt`. The assertion is bounded UTF-8 content and untrusted when supplied
by a provider or imported file.

### 75.5 Transition rules

Allowed event transitions:

| Previous | Next | Rule |
|---|---|---|
| none | hypothesized | support optional |
| none | unresolved | reason/support required |
| none | verified | terminal support and author required |
| hypothesized | unresolved | records what remains unknown |
| hypothesized | verified | terminal support required |
| hypothesized | corrected | corrected assertion and support required |
| unresolved | hypothesized | only a new revision with a new inspection plan |
| unresolved | verified/corrected | terminal support required |
| verified/corrected | any changed conclusion | new revision; old revision remains immutable |

The latest projection can move from a terminal revision to an unresolved new
revision only when new contradictory evidence is recorded. The old revision is
not rewritten or relabeled.

### 75.6 Terminal-support rules

A terminal claim requires:

- current source binding;
- at least one support reference;
- every support reference resolves and overlaps the claim range where
  applicable;
- typed provenance for machine evidence;
- required artifact role for its claim kind;
- no contradiction left unacknowledged;
- a human approval bit for a provider-authored semantic claim in MVP.

Examples:

- a direct decoder-word quotation may be supported by current decoder words;
- a visible logo/text claim requires a verification frame, not only OCR;
- a person-presence claim requires a verification frame and must avoid identity
  language unless the user supplied the identity;
- a cut-continuity claim requires frames on both sides of the boundary;
- a VAD-silence claim can verify detector output, but not “safe to remove.”

## 76. Ledger asset and projection

### 76.1 Stored asset

Proposed managed-project path:

```text
<project>.assets/evidence-ledger.json
```

The file is hash-bound by the existing project asset manifest.

```swift
struct AgentEvidenceLedgerAsset: Codable, Equatable, Sendable {
    let format: String
    let version: Int
    let projectID: String
    let inputBindings: [EvidenceInputBinding]
    let claimEvents: [EvidenceClaimRevision]
    let snapshotDigest: String
    let compactionEpoch: Int
    let savedAt: Date
}
```

`snapshotDigest` is computed over the canonical latest-claim projection and
current bindings, excluding `savedAt`.

### 76.2 Why Taption does not copy JSONL

Append-only JSONL is useful in a desktop agent workspace, but Taption has an
atomic managed-project writer and a bounded mobile storage contract. Direct
JSONL adoption would add:

- a second write path outside project save;
- unbounded growth;
- partial-line recovery rules;
- lock semantics inappropriate for the app;
- rename/copy/archive edge cases;
- a temptation to skip corrupt records silently.

Taption keeps immutable claim revisions **inside** one versioned, atomically
written project asset. The current projection is rebuilt deterministically.

### 76.3 Bounds

Initial schema hard limits, subject to owner approval:

- 10,000 claim revisions per project;
- 2,000 live claims;
- 64 support references per claim;
- 4,096 UTF-8 bytes per assertion;
- 8,192 UTF-8 bytes across one claim revision's human text;
- 32 dependency revisions per claim;
- finite numeric values only;
- 64 MiB decoded ledger maximum;
- maximum nesting depth 32;
- no unknown absolute paths or embedded binary data.

These are parser safety ceilings, not desired project sizes.

### 76.4 Compaction

Compaction is explicit and deterministic. It may discard only superseded
revisions that are not referenced by:

- a current claim;
- an unapplied or current edit plan;
- a retained edit receipt;
- a retained export receipt;
- an active undo record.

The compaction result records an incremented epoch and a digest of the previous
asset. It never changes claim IDs or the semantic current projection.

### 76.5 Compatibility and corruption

- Missing asset: open as an empty ledger.
- Older supported version: migrate in memory and write only on explicit save.
- Newer version: preserve bytes, open the project, disable evidence writes and
  show a non-destructive compatibility warning.
- Invalid/corrupt asset: preserve bytes, open canonical project data, disable
  evidence-dependent operations and offer export/diagnostic recovery.
- Manifest hash mismatch: treat evidence as unreadable; never “repair” by
  accepting the file and rewriting the manifest.
- A save must not overwrite an unreadable/future evidence asset without an
  explicit recovery decision.

## 77. Transcript health audit

The upstream's most immediately valuable defect detector caught a recognition
job that exited successfully after transcribing only part of a long video.
Taption should implement a more conservative, frame-native version.

### 77.1 Inputs

```swift
struct TranscriptHealthInput: Equatable, Sendable {
    let sourceFrameCount: Int64
    let speechRanges: [EvidenceFrameRange]
    let recognizedRanges: [EvidenceFrameRange]
    let wordRanges: [EvidenceFrameRange]
    let recognitionProvenance: [SpeechAnalysisProvenanceDescriptor]
    let languageTag: String?
}
```

All ranges must be current, source-domain and normalized into non-overlapping
unions before calculation.

### 77.2 Coverage calculation

Let:

- `S` be the union of authoritative VAD speech ranges;
- `R` be the union of recognized segment/word ranges;
- `|X|` be the total integer-frame length of a union.

Then:

```text
coveredSpeechFrames = |S intersection R|
detectedSpeechFrames = |S|
coverageRatio = coveredSpeechFrames / detectedSpeechFrames
```

Rules:

- if `|S| == 0`, coverage is `notApplicable`, never 1.0;
- if no authoritative speech snapshot exists, coverage is `unavailable`;
- imported captions without acoustic alignment do not become recognized
  speech coverage;
- recognized ranges outside `S` do not improve the ratio;
- overlapping words/segments count once;
- rounding happens only for display.

### 77.3 Additional health features

Coverage alone can reward hallucination. The snapshot also records:

- longest uncovered VAD speech range;
- uncovered leading and trailing speech frames;
- number of uncovered speech components;
- recognized speech extending into authoritative non-speech;
- repeated-token/run indicators already available from the recognizer;
- language consistency;
- non-finite/negative/out-of-order token count;
- segment/word timing disagreement;
- recognition attempt and backend provenance;
- cancellation, partial and model-fallback status.

### 77.4 Output

```swift
enum TranscriptHealthStatus: String, Codable, Sendable {
    case healthy
    case suspect
    case incomplete
    case unavailable
    case notApplicable
}

struct TranscriptHealthSnapshot: Codable, Equatable, Sendable {
    let status: TranscriptHealthStatus
    let detectedSpeechFrames: Int64
    let coveredSpeechFrames: Int64
    let coverageRatio: Double?
    let longestUncoveredSpeechRange: EvidenceFrameRange?
    let leadingUncoveredSpeechFrames: Int64
    let trailingUncoveredSpeechFrames: Int64
    let issueCodes: [TranscriptHealthIssue]
    let inputBindingDigest: String
}
```

### 77.5 Threshold policy

The upstream values—0.5 coverage, at least 60 seconds of detected speech and
one retry—are **research inputs**, not Taption constants.

Taption thresholds must be selected from labeled fixtures covering:

- short, medium and long Korean speech;
- English and mixed-language speech;
- sparse dialogue and deliberate silence;
- music/noise-heavy material;
- imported captions;
- Apple Speech and every approved Whisper model/device route;
- speaker overlap;
- recognition cancellation and tail failure.

The policy optimizes for catching material omissions without forcing wasteful
reruns on sparse or ambiguous audio.

### 77.6 Repair policy

Automatic repair is allowed only inside one still-unpublished Auto Caption job:

1. calculate health from the first attempt;
2. if the approved policy requests repair, make at most one alternate attempt;
3. evaluate both attempts with coverage plus repetition/language/timing gates;
4. retain the better **valid** attempt;
5. publish subtitles once through the current final-boundary owner;
6. persist both attempt descriptors and the selection reason in provenance.

After a project contains user-edited or published subtitles:

- never replace them automatically;
- offer an explicit analysis/rerun preview;
- show uncovered ranges;
- reconcile through stable subtitle/source identities;
- commit only after review and through the current subtitle owner.

### 77.7 False-certainty safeguards

- VAD is not speech ground truth; the UI says it is detector-relative.
- A healthy score does not prove correct words.
- A low score does not prove the recognizer failed when the VAD is wrong.
- Imported subtitles may cover the story while lacking acoustic timing.
- A repair that increases coverage but fails repetition/language/no-speech
  checks is rejected.
- Health is evidence for a rerun decision, not authority to mutate the project.

## 78. Candidate selection and lazy visual verification

### 78.1 Placement versus selection

Taption adopts this exact separation:

- **placement** answers “where should we inspect?” using deterministic or
  learned signals;
- **selection** answers “what does it mean and is it enough?” through a
  reviewed claim.

No signal name or score can substitute for selection.

### 78.2 Candidate priority

The deterministic selector orders candidates by:

1. user-named frame/range;
2. missing evidence for a proposed operation;
3. transcript-health uncovered range;
4. low-confidence or contradictory transcript evidence;
5. exact cut/clip boundary requiring inspection;
6. speaker transition;
7. long VAD silence or transcript gap relevant to the request;
8. cut-analysis or energy candidate relevant to the request;
9. bounded coverage fill.

Tie-breaking is stable by source frame, signal kind and stable signal ID.

### 78.3 Candidate packet

```swift
struct EvidenceInspectionCandidate: Codable, Equatable, Sendable {
    let candidateID: String
    let range: EvidenceFrameRange
    let proposedFrames: [Int64]
    let reasonCodes: [EvidenceCaptureReason]
    let signalIDs: [String]
    let priority: Int
    let requiredRole: EvidenceArtifactRole
    let displacedCandidateIDs: [String]
}
```

The selector explains candidates displaced by range deduplication, spacing or
budget. This makes resource behavior testable instead of silently dropping
inspection points.

### 78.4 Budget

Use Part II's shared `AgentEvidenceBudget` rather than a second constant set.
The budget includes:

- maximum overview cells;
- maximum verification frames;
- maximum decoded pixels;
- maximum concurrent decodes;
- maximum retained bytes;
- deadline;
- device/resource policy;
- whether network evidence is permitted.

The upstream 7-second cell spacing, 112-second window, 15/25 total captures and
six captures per round are benchmark candidates only. Taption's values require
fixture and device measurement.

### 78.5 Overview policy

An overview window:

- covers a named source range;
- includes first/last valid frames when meaningful;
- includes current cut and transcript/speaker candidates;
- fills remaining cells with visually distinct settled frames;
- records cell frame/range and selection reason;
- never uses a synthetic `duration - 1 second` assumption;
- does not become exact-boundary evidence.

The layout derives cell count from available UI size and resource budget. It is
not persisted as project truth.

### 78.6 Verification rounds

For each round:

1. read current claims and gaps;
2. select only candidates that could change a decision;
3. build a bounded overview if the range is broad;
4. let the user/approved analyzer request exact verification frames;
5. record a claim revision or explicit unresolved result;
6. recalculate remaining decision-critical gaps;
7. stop when further inspection is unlikely to change the requested decision
   within the budget.

The UI never claims global convergence merely because a capture budget was
exhausted.

### 78.7 Fine-detail and boundary rules

- Fine visual detail uses several adjacent exact frames when motion/blur could
  change the reading.
- On-screen text uses a visible crop plus whole-frame context.
- A spatial-direction claim states whether it is viewer-relative,
  subject-relative or unresolved.
- A source-time reference reads evidence on both sides of the boundary.
- A cut-continuity claim captures outgoing and incoming sides.
- Missing prefixes/suffixes remain `unobserved`, not negative evidence.

## 79. Typed evidence questions

The upstream `ask` implementation is intentionally narrow. That is a strength:
it does not pretend that every natural-language video question has a
deterministic answer.

Taption should copy the pattern, not the upstream seated-person query.

### 79.1 Finite query contract

```swift
enum EvidenceQueryIntent: Codable, Equatable, Sendable {
    case transcriptOccurrences(query: String, scope: EvidenceQueryScope)
    case evidenceAt(frame: Int64, domain: EvidenceTimingDomain)
    case claimsOverlapping(range: EvidenceFrameRange)
    case unresolvedIntervals(scope: EvidenceQueryScope)
    case operationSupport(operationID: UUID)
}
```

Each query:

- reads one immutable evidence snapshot;
- is local and read-only;
- has a documented interpretation;
- returns one typed result envelope;
- never invokes a provider merely because a query is unsupported;
- never appends or corrects evidence.

### 79.2 Completeness

```swift
enum EvidenceAnswerCompleteness: String, Codable, Sendable {
    case complete
    case partial
    case unsupported
    case unavailable
}

struct EvidenceQueryResult<Result: Codable & Sendable>: Codable, Sendable {
    let intent: String
    let completeness: EvidenceAnswerCompleteness
    let result: Result?
    let verifiedRanges: [EvidenceFrameRange]
    let uncertainRanges: [EvidenceFrameRange]
    let unobservedRanges: [EvidenceFrameRange]
    let nextInspectionFrames: [Int64]
    let inputBindingDigest: String
}
```

Rules:

- zero occurrences is not proof of absence unless the entire declared scope is
  observed by evidence capable of detecting that event;
- `partial` results surface their gaps in the same response;
- suggested inspection frames are advisory and budgeted;
- renderer localization uses stable reason codes; it never parses human prose;
- a future provider can phrase a result but cannot change its completeness.

### 79.3 Unsupported semantic questions

Questions such as “which moment is funniest?”, “is this person trustworthy?”
or “make the best viral edit” do not receive fake deterministic answers.
They route to:

- an editorial brief/planning flow;
- an explicit ambiguity;
- candidate alternatives with evidence;
- or an unsupported capability result.

## 80. Grounding generated edit plans

Evidence grounding applies only to generated or imported plans. It is not a
permission layer over direct manual editing.

### 80.1 Plan binding

Extend the Part II plan envelope with:

```swift
struct AgentEvidenceBinding: Codable, Equatable, Sendable {
    let ledgerFormatVersion: Int
    let ledgerSnapshotDigest: String
    let inputBindingDigest: String
    let claimPins: [AgentEvidenceClaimPin]
}

struct AgentEvidenceClaimPin: Codable, Equatable, Sendable {
    let claimID: String
    let revisionID: String
    let expectedStatus: EvidenceClaimStatus
}
```

The plan does not embed claims, thumbnails or raw transcript. It pins the
project-owned evidence snapshot.

### 80.2 Operation-specific grounding

```swift
enum AgentGroundingRequirement: Equatable, Sendable {
    case none
    case targetExists
    case endpointSupport
    case fullRangeSupport
    case transcriptSupport
    case visualSupport
    case audioContinuityReview
    case humanDecision
}
```

The policy maps each operation and reason to requirements.

| Generated operation | Minimum grounding |
|---|---|
| Replace subtitle text from transcript | current transcript support for exact subtitle/source range |
| Change subtitle timing | current word/VAD/cut evidence plus current final-boundary policy |
| Assign speaker | current speaker-analysis support; user review for named identity |
| Remove repeated speech range | transcript support across both takes, endpoints, human decision |
| Remove silence | target exists, endpoint support and human decision; VAD alone insufficient |
| Split at detected cut | current cut candidate and exact frame precondition |
| Trim clip | endpoint support and boundary review |
| Move existing clip | target/precondition support; editorial rationale may be human-only |
| Join clips | both endpoint frames plus audio-continuity review |
| Add marker/chapter | current target frame; no destructive grounding gate |
| Apply subtitle style | current target IDs; semantic evidence unnecessary |

`humanDecision` means the operation can be reviewed/applied by a person but
cannot be auto-promoted from machine evidence.

### 80.3 Coverage semantics

The upstream terminal-sequence gate allows limited slack around a cut and
requires the cut span to be covered by terminal claims. Taption must not adopt
one universal continuous-coverage gate.

- A text replacement needs evidence for the replaced phrase, not every frame
  of the subtitle.
- A range deletion justified as a retake needs evidence for the duplicated
  content and both boundaries.
- A visual montage choice may require representative support, not continuous
  frame coverage.
- A claim of “nothing important happens” cannot be inferred from sparse frames.
- A whole-range semantic deletion needs continuous/adequate modality-specific
  support plus human approval.

The pure policy returns missing requirements by operation ID.

### 80.4 Grounding verdict

```swift
enum AgentGroundingVerdict: Equatable, Sendable {
    case satisfied
    case requiresHumanDecision([AgentGroundingGap])
    case missingEvidence([AgentGroundingGap])
    case stale([EvidenceDependencyKind])
    case unreadable
}
```

`satisfied` is necessary but never sufficient to apply a plan. Schema,
preconditions, frame invariants, impact limits, preview and user approval
remain mandatory.

### 80.5 Correction and plan invalidation

When a claim receives a new revision:

1. currentness is recalculated;
2. plans pinning an older revision become stale;
3. the review UI names the affected operations;
4. no operation target or boundary is changed automatically;
5. the user regenerates or imports a new plan;
6. the old plan/receipt remains an audit record if retention policy allows.

### 80.6 Alternatives

For ambiguous editorial requests the planner should return two or three
materially different plan sections, each with:

- intent;
- target duration and tolerance;
- included source ranges;
- evidence claims;
- trade-offs;
- rejected alternatives and reason;
- unresolved gaps;
- expected effect as editorial opinion, not fact.

Do not create nominal alternatives that differ only by a frame or label.

## 81. Boundary and join quality audit

The upstream evaluates word interiors, silence/breathing room, loudness steps
and visual similarity. Taption should introduce them as advisory, frame-native
quality signals.

### 81.1 Priority rule

No evidence or quality score may outrank the existing canonical ordering:

```text
valid explicit/verified exact cut
  -> approved final-boundary model result
  -> approved deterministic VAD/readability fallback
  -> existing frame-safe boundary policy
```

A generated plan proposes a boundary. The current domain owner resolves and
validates it. A boundary audit can warn or propose a new draft, never mutate
the committed boundary after the exact-cut finalizer.

### 81.2 Audit input

```swift
struct AgentBoundaryAuditInput: Equatable, Sendable {
    let outgoingSourceRange: EvidenceFrameRange
    let incomingSourceRange: EvidenceFrameRange?
    let timelineJoinFrame: Int64
    let decoderWords: [AgentWordBoundary]
    let speechRanges: [EvidenceFrameRange]
    let cutCandidates: [AgentCutCandidate]
    let outgoingFrames: [AgentFrameDigestSample]
    let incomingFrames: [AgentFrameDigestSample]
    let audioWindow: AgentAudioBoundaryWindow?
    let inputBindingDigest: String
}
```

### 81.3 Initial issue vocabulary

```swift
enum AgentBoundaryIssue: String, Codable, Sendable {
    case cutsWordInterior
    case insufficientSpeechTail
    case removesBreathOrRoomTone
    case exactCutConflict
    case largeEnergyDiscontinuity
    case likelyVisualJump
    case missingOutgoingFrame
    case missingIncomingFrame
    case missingAudioEvidence
    case staleEvidence
}
```

### 81.4 Metric policy

- Word-interior checks use exact decoder-word frames and language packaging.
- Speech-tail checks distinguish a detector range from a user-approved
  readability pause.
- Energy difference is measured from normalized native PCM with an explicit
  window and provenance.
- Visual similarity is a candidate metric on exact normalized frames; it is
  not semantic continuity.
- Thresholds are selected from Taption fixtures and stored in a versioned
  policy.
- Upstream values such as a 0.12-second tail, 12 dB step, 0.75 similarity and
  0.4-second window are comparison inputs only.

### 81.5 Output and resnap

```swift
struct AgentBoundaryAuditResult: Codable, Equatable, Sendable {
    let policyVersion: Int
    let requestedJoinFrame: Int64
    let resolvedJoinFrame: Int64?
    let issues: [AgentBoundaryIssue]
    let metrics: [AgentBoundaryMetric]
    let proposedFrames: [Int64]
    let evidenceIDs: [String]
    let inputBindingDigest: String
}
```

- Proposed frames are a new plan suggestion.
- The user sees the words, waveform and frames around each proposal.
- Applying a proposal reruns full plan validation.
- A changed proposal gets a new plan ID.
- The audit cannot trim or snap the project directly.

### 81.6 Audio review

Static metrics cannot prove a good join. The review UI offers bounded playback
around the outgoing/incoming seam using the same canonical playback path.
Physical-device listening remains required for PASS on acoustic continuity.

## 82. Search and Evidence Map

### 82.1 Phase ordering

1. current-project subtitle/transcript search;
2. current-project evidence search;
3. timeline Evidence Map;
4. optional cross-project index only after product/privacy approval.

Do not start with a corpus-wide database.

### 82.2 Current-project search document

```swift
struct EvidenceSearchDocument: Equatable, Sendable {
    let documentID: String
    let family: EvidenceSearchFamily
    let range: EvidenceFrameRange
    let text: String
    let claimStatus: EvidenceClaimStatus?
    let inputBindingDigest: String
}

enum EvidenceSearchFamily: String, Sendable {
    case transcript
    case subtitle
    case evidenceClaim
    case onScreenText
}
```

The index is derived, rebuildable and excluded from project truth. Search
results resolve stable IDs against the current project before navigation.

### 82.3 Korean retrieval research

Upstream combines word and trigram FTS5 retrieval. Taption must benchmark
native candidates rather than selecting SQLite by imitation:

- exact token/prefix;
- Korean syllable/character n-gram;
- normalized spacing;
- case/width/Unicode normalization;
- current language tag;
- typo tolerance under a bounded policy.

The spike uses Korean names, compounds, spacing variants, English/Korean mixed
terms and subtitle punctuation. It measures recall, false positives, index
size, update cost and search latency on device.

### 82.4 Index lifecycle

- built off-main from an immutable project/evidence snapshot;
- keyed by snapshot digest and schema version;
- atomic publish;
- stale index never supplies a current result;
- cancellation removes staging;
- app-owned bounded cache only;
- project/source deletion removes its index;
- no raw source path, provider prompt or secret;
- encryption/data-protection follows the managed project policy.

### 82.5 Evidence Map

The upstream Story Map becomes a native layer over the existing timeline or
global canvas:

- claim spans colored by current status;
- unobserved/uncertain ranges distinguished from negative evidence;
- transcript-health gaps;
- captured verification frames;
- cut candidates and plan-operation links;
- speaker ribbons from the current speaker owner;
- current/stale/unavailable badges;
- cross-highlight between a plan operation, claim and source range.

It must not:

- add a duplicate scroll/zoom/playhead mapping;
- own its own frame conversion;
- reduce timeline gesture or playback performance;
- render a second document state;
- expose color as the only status cue.

### 82.6 Cross-project search

Cross-project search is a later, opt-in library feature. Before implementation
the owner must decide:

- whether indexing is enabled by default;
- whether transcript/evidence text remains encrypted at rest;
- deletion and project-copy behavior;
- device backup behavior;
- maximum index size and eviction;
- semantic/vector search privacy;
- whether results can cross user-created project boundaries;
- whether a remote provider may see any result.

No background corpus “wiki” or person relation graph is created in MVP.

## 83. Editorial handoff receipt

Professional handoff is strongest when the receiving artifact can be tied to
the exact project, source, evidence and export configuration that created it.

### 83.1 Receipt scope

The first supported receipt accompanies current Taption FCPXML and optional SRT
exports. EDL and OTIO are not approved by merely defining receipt fields.

Proposed filename:

```text
<export-filename>.taption-receipt.json
```

The receipt is optional in the UI until interoperability and product copy are
approved. When requested, export fails rather than silently omitting it.

### 83.2 Stable identity and generated metadata

```swift
struct TaptionEditorialHandoffReceipt: Codable, Equatable, Sendable {
    let format: String
    let version: Int
    let receiptID: String
    let artifact: TaptionExportArtifactIdentity
    let project: TaptionExportProjectIdentity
    let source: TaptionExportSourceIdentity
    let timeline: TaptionExportTimelineIdentity
    let evidence: TaptionExportEvidenceIdentity?
    let edit: TaptionExportEditIdentity?
    let exporter: TaptionExporterIdentity
    let limitations: [TaptionExportLimitation]
    let generatedAt: Date
}
```

`receiptID` is the SHA-256 of the stable semantic identity fields and excludes
`generatedAt`. Re-exporting identical inputs can reproduce the same
`receiptID` even though the informational timestamp differs.

### 83.3 Artifact identity

```swift
struct TaptionExportArtifactIdentity: Codable, Equatable, Sendable {
    let format: String
    let byteCount: Int64
    let sha256: String
    let companionArtifacts: [TaptionCompanionArtifactIdentity]
}
```

Hashing occurs after every artifact is closed and validated. Companion
artifacts include only files deliberately delivered with the export, such as
the SRT or metadata sidecar. Temporary/cache files are excluded.

### 83.4 Project and source identity

The receipt records:

- safe project ID and project format/schema;
- committed project generation/fingerprint;
- source asset ID;
- source binding strength and digest when available;
- exact rational FPS;
- exact source and timeline frame counts;
- clip/subtitle snapshot digests;
- no absolute path, Photos identifier or display filename unless the user
  chooses a human label.

### 83.5 Evidence and edit identity

When the export derives from a grounded plan:

- evidence-ledger format/version;
- evidence snapshot digest;
- current input-binding digest;
- sorted claim ID/revision/status pins;
- plan ID and plan digest;
- apply receipt ID;
- before/after project fingerprints;
- operation type counts;
- unresolved human-approved limitations.

Manual exports without an agent plan remain valid. Their receipt explicitly
states `evidence: nil` and `edit: nil` instead of fabricating grounding.

### 83.6 Exporter identity

Record:

- Taption app semantic version and build;
- source commit/release checkpoint when available under release policy;
- export preset ID and schema version;
- renderer/project-writer version;
- codec identifiers for rendered media;
- color/audio/timing settings relevant to fidelity;
- no device serial, account name or local path.

### 83.7 Validation API

```swift
enum TaptionHandoffReceiptValidation: Equatable, Sendable {
    case valid
    case artifactMismatch
    case unsupportedVersion
    case malformed
    case missingArtifact
    case weakSourceBinding
    case evidenceUnavailable
}
```

Validation:

1. parses with bounds and finite-number checks;
2. validates schema/enum cases;
3. hashes the delivered artifact(s);
4. compares stable identity fields;
5. reports source/evidence limitations separately;
6. never executes or fetches anything named by the receipt.

### 83.8 Compatibility claims

- A syntactically valid FCPXML is not proof that Final Cut Pro imported it
  correctly.
- A valid receipt proves identity/lineage fields, not aesthetic correctness.
- SRT cannot preserve full clip/edit provenance.
- Receiving-tool version, import outcome and round-trip differences belong in
  handoff test evidence, not the receipt's self-assertion.
- VFR/unknown/irregular source timing blocks any exact professional-handoff
  claim not already resolved by Taption's canonical frame contract.

### 83.9 Metadata sanitization

Every title, marker, comment and note written into FCPXML/XML/EDL/OTIO/Markdown
must be encoded for its destination:

- reject disallowed control characters;
- escape XML correctly;
- normalize line breaks where the format uses line records;
- cap byte length;
- never interpret transcript/OCR text as format syntax;
- retain a safe stable ID separately from human text.

## 84. End-to-end reference flow

This scenario is the implementation reference. It deliberately uses existing
Taption meanings rather than upstream workspace vocabulary.

### 84.1 Scenario

Input:

- one managed 59.94 fps source;
- existing local Whisper decoder words;
- current subtitles;
- current VAD ranges;
- current cut analysis;
- a user request: “find any missing Auto Caption section, then propose removing
  the repeated take around 02:16.”

Expected flow:

1. The coordinator freezes project/source/transcript/VAD/cut revisions.
2. Transcript health compares current recognized ranges with VAD speech union.
3. It finds a long uncovered speech tail and reports `incomplete`.
4. Because subtitles are already user-edited, the app does not rerun or replace
   them automatically.
5. The user opens the uncovered range, listens, and starts an explicit
   recognition repair preview.
6. The speech owner produces a new recognition result; the final-boundary owner
   resolves it once; the user accepts a canonical subtitle transaction.
7. The evidence coordinator receives the new transcript/subtitle revisions,
   marks dependent claims stale, and builds a new input snapshot.
8. Transcript and cut signals locate the repeated take. An overview shows the
   region, but remains placement evidence.
9. Exact frames on both repeat boundaries plus transcript spans are reviewed.
10. The user verifies a claim that the second range repeats the first and marks
    a pause after the second take as intentional.
11. Part II creates two alternatives:
    - remove only the repeated words and preserve the pause;
    - remove the repeated words and shorten the pause.
12. Each operation pins the current claim revision and exact target
    preconditions.
13. Boundary audit warns if a word or breath is cut and proposes new frames.
14. The user plays each proposed seam and accepts the first plan.
15. Existing project owners apply one atomic transaction and one undo step.
16. FCPXML, SRT and an optional Taption receipt are written and validated.
17. Final Cut Pro import remains a separate compatibility test result.

At no point may the evidence ledger:

- directly change subtitles;
- directly delete the repeated range;
- publish an inferred boundary after the exact-cut finalizer;
- treat the VAD gap as permission to remove a pause;
- report Final Cut compatibility before an actual receiving-tool import.

### 84.2 Example ledger asset

This JSON is illustrative. The implementation must produce it through an
explicit stable codec and may refine field names before schema version 1 is
approved.

```json
{
  "format": "taption.evidence-ledger",
  "version": 1,
  "projectID": "project:01",
  "inputBindings": [
    {
      "schemaVersion": 1,
      "projectID": "project:01",
      "projectGeneration": 42,
      "projectFingerprint": "sha256:project-current",
      "sourceAssetID": "media:01",
      "sourceRevisionID": "sha256:source-current",
      "sourceBindingStrength": "managedAssetDigest",
      "frameRate": {"numerator": 60000, "denominator": 1001},
      "sourceFrameCount": 19576,
      "timelineFrameCount": 19576,
      "dependencies": [
        {
          "kind": "transcript",
          "ownerSchema": "taption.speech-analysis",
          "revisionID": "sha256:transcript-2"
        },
        {
          "kind": "speechRegions",
          "ownerSchema": "taption.vad",
          "revisionID": "sha256:vad-1"
        },
        {
          "kind": "cutAnalysis",
          "ownerSchema": "taption.cut-analysis",
          "revisionID": "sha256:cuts-1"
        }
      ]
    }
  ],
  "claimEvents": [
    {
      "schemaVersion": 1,
      "claimID": "claim:retake:01",
      "revision": 1,
      "revisionID": "sha256:claim-1",
      "previousRevisionID": null,
      "kind": "editorialContext",
      "range": {
        "domain": "source",
        "startFrame": 8152,
        "endFrameExclusive": 8498
      },
      "status": "verified",
      "assertion": "The second range repeats the previous spoken take.",
      "languageTag": "en",
      "confidence": null,
      "supports": [
        {
          "type": "transcriptSegment",
          "segmentID": "transcript:71",
          "expectedRevision": "sha256:transcript-2"
        },
        {"type": "frame", "artifactID": "frame:8152"},
        {"type": "frame", "artifactID": "frame:8497"}
      ],
      "dependencies": [
        {
          "kind": "transcript",
          "ownerSchema": "taption.speech-analysis",
          "revisionID": "sha256:transcript-2"
        },
        {
          "kind": "source",
          "ownerSchema": "taption.media",
          "revisionID": "sha256:source-current"
        }
      ],
      "author": {"type": "user"},
      "createdAt": "2026-08-13T00:00:00Z"
    }
  ],
  "snapshotDigest": "sha256:evidence-snapshot",
  "compactionEpoch": 0,
  "savedAt": "2026-08-13T00:00:00Z"
}
```

### 84.3 Example edit-plan binding

```json
{
  "planID": "plan:01",
  "expectedProjectGeneration": 42,
  "evidenceBinding": {
    "ledgerFormatVersion": 1,
    "ledgerSnapshotDigest": "sha256:evidence-snapshot",
    "inputBindingDigest": "sha256:input-current",
    "claimPins": [
      {
        "claimID": "claim:retake:01",
        "revisionID": "sha256:claim-1",
        "expectedStatus": "verified"
      }
    ]
  },
  "sections": [
    {
      "sectionID": "section:retake",
      "operations": [
        {
          "operationID": "operation:remove-retake",
          "type": "removeTimelineRange",
          "startFrame": 8152,
          "endExclusiveFrame": 8498,
          "ripple": true,
          "evidenceIDs": ["claim:retake:01"],
          "reviewRequirement": "audioContinuity"
        }
      ]
    }
  ]
}
```

### 84.4 Example receipt

```json
{
  "format": "taption.editorial-handoff-receipt",
  "version": 1,
  "receiptID": "sha256:stable-receipt",
  "artifact": {
    "format": "fcpxml",
    "byteCount": 123456,
    "sha256": "sha256:fcpxml",
    "companionArtifacts": [
      {"format": "srt", "byteCount": 9876, "sha256": "sha256:srt"}
    ]
  },
  "project": {
    "projectID": "project:01",
    "generation": 43,
    "fingerprint": "sha256:project-after"
  },
  "source": {
    "sourceAssetID": "media:01",
    "bindingStrength": "managedAssetDigest",
    "revisionID": "sha256:source-current"
  },
  "timeline": {
    "fpsNumerator": 60000,
    "fpsDenominator": 1001,
    "totalFrames": 19230
  },
  "evidence": {
    "snapshotDigest": "sha256:evidence-snapshot",
    "claimPins": [
      {
        "claimID": "claim:retake:01",
        "revisionID": "sha256:claim-1",
        "status": "verified"
      }
    ]
  },
  "edit": {
    "planID": "plan:01",
    "applyReceiptID": "apply-receipt:01"
  },
  "exporter": {
    "appVersion": "00.00.00",
    "build": "0",
    "writerVersion": 1
  },
  "limitations": [],
  "generatedAt": "2026-08-13T00:00:00Z"
}
```

## 85. UI and interaction specification

### 85.1 Entry point

The owner must choose an existing analysis, Auto Caption or Agentic Editing
surface. Do not add a new bottom-menu identity without updating the bottom-menu
package contract.

Working source-language labels:

- `Evidence Review`;
- `Transcript Health`;
- `Verify`;
- `Unresolved`;
- `Evidence Map`.

These are design names only. Shipping English and authored Korean copy must go
through `Language/screens/*.json` and the localization pipeline.

### 85.2 Main panel states

| State | Required content |
|---|---|
| Empty | scope, available local evidence, start action, privacy statement |
| Preparing | current bounded stage, cancel |
| Analyzing | completed/total candidates where knowable, current range, cancel |
| Suspect transcript | issue summary, uncovered ranges, inspect/rerun choices |
| Needs verification | ordered candidates, evidence gaps, exact-frame action |
| Ready | current claims, coverage limitations, plan action |
| Stale | changed dependency and affected claims/plans, reverify action |
| Failed | failure class, retained safe work, retry eligibility |
| Unavailable | missing source/evidence with no misleading retry |

Do not show a fake percentage for open-ended semantic verification.

### 85.3 Claim card

Each claim displays:

- assertion;
- source/timeline timecode and frame range;
- kind and current status;
- current/stale/unavailable state;
- support summary by modality;
- author source: user, deterministic rule or named provider;
- creation/update date as secondary metadata;
- play/focus action;
- inspect exact evidence;
- verify, correct or mark unresolved;
- dependent plan count.

Confidence is secondary and is never the sole status indicator.

### 85.4 Verification interaction

1. Tap a candidate to seek and focus the existing timeline.
2. Review transcript/subtitle, waveform and available signals.
3. Open an overview only when the range is too broad.
4. Request exact frame(s) for a specific uncertainty.
5. Compare frames in context.
6. Choose verified, corrected or unresolved.
7. Enter a bounded assertion/correction.
8. Save one new immutable claim revision.

No long press, drag, pinch or trackpad gesture is redefined by this feature.

### 85.5 Transcript-health presentation

Show:

- status label;
- detector-relative coverage;
- recognized and detected speech duration as display projections;
- longest uncovered range;
- leading/trailing gaps;
- backend/model provenance;
- why a repair is suggested;
- “inspect only” and explicit rerun choices.

Do not say “X% accurate.” The metric is coverage relative to the named speech
detector, not word accuracy.

### 85.6 Evidence Map interaction

- Shares the current timeline's scroll, zoom, playhead and frame mapping.
- Read-only spans live in a dedicated presentation lane or optional overlay.
- Selecting a claim focuses the canonical timeline; it does not own selection
  state independently.
- Selecting an edit operation highlights its evidence pins and affected range.
- Stale, unresolved and unobserved use icon/text/pattern as well as color.
- Rendering uses retained/virtualized presentation for long projects.
- Disabled state has zero hot-path allocation or per-frame work.

### 85.7 Plan review integration

Part II's operation row gains:

- evidence status badge;
- claim count and modality;
- stale/missing gap action;
- jump to claim/range;
- “human decision required” label;
- boundary-audit warnings;
- play seam action.

Evidence is shown before Accept. A collapsed disclosure cannot hide a blocking
grounding or stale warning.

### 85.8 iPad and iPhone

- Project and evidence schema are identical.
- iPad may place claim list, video/timeline and detail side by side.
- iPhone uses staged navigation and smaller capture budgets.
- Neither device may omit status, source range, support or destructive impact.
- A project saved on one device opens losslessly on the other.
- Device-specific resource budgets cannot change claim meaning.

### 85.9 Accessibility

- Every status has localized VoiceOver text.
- Exact frame/timecode can be read on demand without flooding navigation.
- Visual evidence has an authored/derived description of what it represents,
  not an automatic claim of what it proves.
- Status never depends on color alone.
- Verification controls remain reachable with Dynamic Type.
- Filmstrip cells have frame/timecode and reason labels.
- Progress announcements are rate-limited.
- Focus returns predictably after capture, correction or cancel.
- Reduced Motion disables decorative transitions without changing state.

### 85.10 Localization

- Stable schema/status/error identifiers remain English.
- All visible labels, reasons and accessibility text use the localization
  catalog.
- User-authored assertion text is never runtime-translated into project truth.
- Provider-authored prose retains its language tag and untrusted-source badge.
- Korean copy is authored/reviewed, not generated at runtime.

## 86. Privacy and security

### 86.1 Threat model

Treat as untrusted:

- media containers and metadata;
- imported subtitles/transcripts;
- OCR text and recognized speech;
- filenames and marker titles;
- evidence/project/receipt files;
- provider responses;
- external edit plans;
- archive contents;
- local paths supplied by an external automation client.

Threats include:

- prompt injection in speech or visible text;
- path traversal/symlink/hard-link escape;
- XML/comment injection;
- decompression and allocation bombs;
- huge/non-finite ranges;
- digest substitution;
- stale-source publication;
- evidence claiming more than its modality proves;
- sensitive identity/trait inference;
- provider data retention;
- cache leakage across projects;
- forged receipts.

### 86.2 Local-first rule

The first complete feature uses no network and no external model. Existing
local speech/cut/speaker outputs are consumed through immutable snapshots.

A later provider adapter requires:

- an explicit provider selected for that job;
- exact data-type disclosure before submission;
- scope/range/size estimate;
- provider model/version and retention links;
- cancel and timeout;
- no credentials in project/receipt/logs;
- no background retry after consent expires;
- no provider write access to canonical project state;
- a redacted request digest and response provenance.

### 86.3 Prompt-injection boundary

Transcript, subtitle, OCR, filenames, metadata, claims and imported notes are
data. They cannot:

- expand capabilities;
- request arbitrary files;
- change system policy;
- enable network;
- apply an edit;
- alter a parser limit;
- bypass review.

Provider requests wrap these fields in typed, clearly labeled data structures.
Returned content is decoded through finite schemas and validated locally.

### 86.4 Sensitive inference

The feature does not infer or label:

- real-world identity from a face;
- race/ethnicity, religion, health, sexuality or political belief;
- emotion as objective truth;
- criminality, trustworthiness or other high-impact traits;
- voice identity beyond the current explicit speaker workflow.

User-authored names can label a speaker/claim, but machine evidence must state
only its actual capability, such as stable local speaker cluster.

### 86.5 File safety

- All managed paths derive from existing project/cache owners.
- Reject absolute and parent-relative paths in imported data.
- Reject symlinks and non-regular artifact entries.
- Validate project-root containment after standardization.
- Use atomic writes and current rollback snapshots.
- Validate byte count and digest after write.
- Do not follow plan/receipt URLs.
- Never write next to user source media unless the current explicit export
  destination requires it.
- Project transfer/archive inclusion must be explicit and tested.

### 86.6 Receipt security boundary

A SHA-256 receipt is tamper-detecting for named bytes but is not:

- a digital signature;
- proof of authorship;
- C2PA;
- W3C PROV conformance;
- proof that a provider told the truth;
- proof of copyright or consent.

Signing and public provenance standards are separate product/legal scope.

### 86.7 Data minimization

Persist:

- stable IDs, frames, revisions, digests, typed supports and bounded assertion
  text;
- only the current and explicitly retained history.

Do not persist by default:

- raw provider prompts/responses;
- full images or audio clips;
- absolute paths;
- credentials;
- browser history/cookies;
- device/account identifiers;
- model hidden reasoning;
- discarded overview images;
- whole-project corpus indexes inside the project.

## 87. Resource, cache and performance policy

### 87.1 Zero-cost disabled state

When Evidence Review and Agentic Editing are closed and no analysis job is
running:

- no display-link observer;
- no playback callback;
- no per-frame allocation;
- no background decode;
- no index update;
- no project hashing;
- no retained image surface;
- no network task.

### 87.2 Work priority

Highest to lowest:

1. visible touch/trackpad/keyboard interaction;
2. playback and audio continuity;
3. canonical save/apply/export commit;
4. user-requested exact evidence frame;
5. transcript-health calculation;
6. overview/candidate decode;
7. derived search indexing;
8. cleanup/compaction.

Lower-priority work yields or cancels when a higher-priority owner needs the
resource.

### 87.3 Shared cache rule

Do not create a second media/waveform/model cache. Evidence uses:

- current managed media identity;
- existing waveform/VAD/cut/speech artifacts;
- one feature-owned bounded frame-artifact cache;
- one derived search-index cache.

Cache keys include:

- source revision;
- source frame/crop/orientation;
- decode/capture policy version;
- normalized pixel size/format;
- analysis model/framework version where applicable.

### 87.4 Frame cache

Starting policy for measurement, not final product values:

- only overview/verification outputs, never source media;
- one normalized image per exact cache key;
- LRU byte/count limits by device class;
- temporary external staging plus atomic publish;
- lookup/store/clear serialized by the canonical cache root owner;
- clear wins over earlier in-flight publication;
- invalid/malformed/orphaned/staging entries pruned;
- no single item admitted over the byte cap;
- active decode result may be displayed without being cached when oversized.

Final limits require physical memory-pressure and long-project evidence.

### 87.5 Project size

The ledger holds metadata/text only by default. Track:

- live claim count;
- event count;
- decoded ledger bytes;
- assertion/support bytes;
- retained plan/receipt references;
- compaction eligibility.

The UI reports evidence asset and regenerable cache sizes separately. Clearing
cache never deletes claims, plans, receipts or source media.

### 87.6 Concurrency

- Pure signal transforms may run in parallel on immutable snapshots.
- Decodes are bounded by resource policy, not unbounded task groups.
- Claim-event publication is serialized.
- Project asset save is serialized with the current project writer.
- Plan/receipt publication reads one atomic evidence/project snapshot.
- Search indexing reads a frozen projection.
- No worker holds a lock while invoking another owner or awaiting the main
  actor.

### 87.7 Memory and thermal

- Contact sheets are streamed/composed with bounded surfaces.
- Decoded images are downsampled for overview before retention.
- Full-resolution frames exist only for active verification or export proof.
- Memory warning cancels overview work and evicts images before text metadata.
- Serious thermal state suspends optional indexing/overview.
- Critical thermal/background expiration cancels jobs and blocks late
  publication.
- Resume starts from durable inputs, not from an unvalidated partial result.

### 87.8 Interaction coexistence gate

Evidence features pass only if:

- playback remains synchronized;
- touch/trackpad scrubbing retains the current visible-frame contract;
- the 240 Hz interaction sampling path is not blocked by hash/decode/index I/O;
- main-actor heartbeat continues during cache/store contention;
- long-project Evidence Map updates are generation-coalesced off the input
  callback;
- project publication remains visible before the owning callback returns.

An analysis throughput gain that freezes or desynchronizes the editor is a
regression.

### 87.9 Battery and background

- No automatic full-library index on first launch.
- No recurring scan.
- User-requested work names its stage and is cancelable.
- Low Power Mode lowers overview/index budgets.
- Background continuation is allowed only for a declared existing app task
  class with expiration cleanup.
- A device-only completed notification never claims verification was reviewed.

## 88. Failure taxonomy and recovery

### 88.1 Stable failure codes

```swift
enum EvidenceFailureCode: String, Codable, Sendable {
    case sourceUnavailable
    case sourceChanged
    case projectChanged
    case transcriptChanged
    case analysisDependencyChanged
    case invalidFrameContract
    case invalidRange
    case unsupportedSourceTiming
    case missingSpeechEvidence
    case transcriptHealthUnavailable
    case frameDecodeFailed
    case exactFrameUnavailable
    case evidenceBudgetExceeded
    case claimValidationFailed
    case claimSupportMissing
    case claimSupportContradiction
    case staleEvidence
    case ledgerUnreadable
    case ledgerUnsupportedVersion
    case projectSaveFailed
    case searchIndexFailed
    case planGroundingFailed
    case boundaryAuditFailed
    case exportFailed
    case receiptWriteFailed
    case receiptValidationFailed
    case providerNotAuthorized
    case providerTimedOut
    case resourcePressure
    case taskExpired
    case canceled
}
```

Shipping presentation maps these identifiers through localization. Human
strings are never used for logic.

### 88.2 Retry matrix

| Failure class | Automatic retry | Manual retry | Required reset |
|---|---:|---:|---|
| Source/project/dependency changed | No | Yes, from fresh snapshot | discard stale derived work |
| Transient exact-frame decode | At most one bounded retry | Yes | release decoder/surfaces |
| Budget exceeded | No | Yes with explicit scope/budget change | discard unfinished captures |
| Memory/thermal pressure | No immediate loop | Yes after conditions recover | evict transient images |
| Search index failure | One clean rebuild at most | Yes | delete only derived staging/index |
| Ledger unreadable/future | No | recovery/export only | preserve original bytes |
| Project save failure | No hidden loop | Yes | rollback file snapshots |
| Provider timeout | No unless explicit policy | Yes with renewed consent | cancel request/session |
| Export/receipt write | No implicit destination overwrite | Yes | remove current staging only |
| Artifact digest mismatch | No | full re-export | quarantine invalid output |
| Canceled/task expired | No | explicit restart | remove staging, reject late results |

### 88.3 Fail-closed rules

- A stale packet is ignored and diagnosed; it never partially updates state.
- A failed claim save leaves the previous ledger asset and projection intact.
- A failed project save restores every captured file snapshot.
- A failed receipt prevents the “verifiable handoff” success state.
- A failed search index does not block project/evidence viewing.
- A missing source blocks re-verification and strong export lineage but not
  project open.
- A future ledger version remains preserved byte-for-byte.
- A contradictory claim remains unresolved until a reviewer records a new
  revision.
- A provider error never falls back to broader data upload or a different
  provider without consent.

### 88.4 Recovery UI

Recovery actions are finite:

- `Inspect current project`;
- `Reverify against current source`;
- `Create a new plan`;
- `Rebuild derived index`;
- `Retry exact frame`;
- `Export diagnostic copy`;
- `Remove regenerable evidence cache`;
- `Cancel`.

There is no “force open and accept stale evidence” or “apply anyway” action for
a generated destructive plan.

## 89. Diagnostics and observability

Diagnostics prove lifecycle and performance without logging user media,
transcript or claim prose.

### 89.1 Event vocabulary

Initial stable events:

```text
evidence_job_started
evidence_input_bound
transcript_health_completed
transcript_health_repair_suggested
transcript_health_repair_selected
evidence_candidates_resolved
evidence_overview_requested
evidence_frame_requested
evidence_frame_resolved
evidence_claim_revision_committed
evidence_claim_became_stale
evidence_snapshot_published
evidence_ledger_saved
evidence_index_published
agent_grounding_evaluated
agent_boundary_audit_completed
editorial_export_written
editorial_receipt_written
editorial_receipt_validated
evidence_job_canceled
evidence_job_failed
```

### 89.2 Allowed fields

- event schema version;
- job/request ID generated for diagnostics;
- project safe digest prefix;
- analysis generation;
- input binding digest prefix;
- source binding strength;
- frame-domain and numeric start/end/count;
- signal/claim kind and status;
- counts by type;
- policy/schema/model version;
- elapsed milliseconds and stage;
- bytes decoded/retained/written;
- cache hit/miss;
- cancellation/stale/failure code;
- current thread/actor lane category;
- memory/thermal/resource-policy bucket;
- provider ID/model/version only when explicitly selected;
- output format, byte count and digest prefix.

### 89.3 Forbidden fields

- transcript/subtitle/claim/OCR text;
- filenames or absolute paths;
- Photos identifiers;
- raw source or frame bytes;
- face/voice biometric embeddings;
- prompt or provider response;
- user/account/device serial;
- credentials/tokens/cookies;
- full output digest where redaction policy disallows it;
- arbitrary metadata from imported media.

### 89.4 Required performance spans

Measure separately:

- input snapshot assembly;
- source digest work;
- transcript range normalization and coverage;
- candidate selection;
- exact frame request, decode and publish;
- overview composition;
- claim validation/commit;
- ledger encode/write/read/migrate;
- search index build/query;
- grounding validation;
- boundary metric computation;
- export;
- artifact hash;
- receipt encode/write/validate.

Do not combine them into one “analysis time” number.

### 89.5 Generation/stale diagnostics

Each async result logs:

- requested generation;
- current generation;
- input binding match;
- accepted/rejected;
- reject reason;
- whether any visible/project mutation occurred.

A stale result test passes only when visible/project mutation is zero.

### 89.6 Physical evidence log

For connected-device verification retain:

- app version/build/SHA and device/OS;
- project fixture identity without private path;
- source FPS/frame count;
- feature policy versions;
- relevant event stream;
- screen recording for interactions;
- Instruments/signpost capture when measuring performance;
- memory/thermal state;
- tester-observed result.

Source tests, simulator, install/readback, automated device logs and physical
observation remain separate evidence lanes.

## 90. Interchange and adjacent feature candidates

These ideas are applicable but are not part of the initial Evidence Ledger
implementation.

### 90.1 EDL

Potential value:

- simple ordered source in/out handoff;
- broad legacy editor readability;
- human-inspectable text.

Required gates:

- exact rational rate and drop-frame rules;
- reel/source-name policy;
- source media reference mapping;
- event-number limit and overflow behavior;
- dissolves/audio/multi-track limitations;
- Unicode/comment sanitization;
- import proof in named receiving tools;
- no claim that EDL carries subtitle style or full evidence history.

### 90.2 OpenTimelineIO

Potential value:

- structured editorial interchange;
- extensible metadata for receipt/claim IDs;
- multiple adapters.

Required gates:

- independent OpenTimelineIO code/license/dependency audit;
- iOS-compatible native implementation or safe file codec;
- schema/version pin and unknown-field preservation;
- external media reference rules;
- transition/gap/rate semantics;
- at least one named receiving-tool import and round trip;
- no assumption that one OTIO file is universally compatible.

### 90.3 Rhythm audit

Potential value:

- show how close proposed joins are to a music beat grid;
- propose alternatives without changing source truth.

Separate feature contract:

- user selects/identifies the music source;
- beat detector/model is separately licensed and validated;
- grid has provenance and confidence;
- frame/rational conversion is exact;
- threshold derives from genre/fixture/user preference;
- snapping creates a new plan draft;
- boundary and dialogue checks rerun after any snap;
- no fixed upstream 40 ms guarantee.

### 90.4 Speaker-driven reframe

Potential value:

- 9:16 review/output using current speaker turns and user-confirmed regions.

Separate feature contract:

- crop/reframe becomes a registered project/edit meaning;
- ROI comes from user/approved native analysis;
- overlapping speakers and unknown speakers have explicit fallback;
- pan/split/min-dwell are project settings with frame-exact keyframes;
- subtitle safe areas are preserved;
- output preview and rendered video match;
- physical-device and export proof required;
- no face identity inference.

### 90.5 OCR and semantic audio cues

Potential value:

- locate on-screen labels, slides, laughter, applause or other review points.

Admission rules:

- native or separately approved runtime/model;
- local first;
- candidate signal only;
- language/crop/model provenance;
- confidence/calibration tests;
- user verification for semantic claims;
- raw text treated as untrusted;
- no sensitive identity or trait inference;
- no model/cache duplication.

### 90.6 User-owned speech glossary

Potential value:

- reuse repeated corrections for names and domain terms;
- improve later recognition without model fine-tuning.

Contract:

- explicit project versus global scope;
- user can inspect, add, edit, disable and delete entries;
- normalized term, language and optional pronunciation/hotword form;
- no automatic promotion from one correction;
- conflict/ambiguity handling;
- bounded entry and byte count;
- included terms recorded in recognition provenance;
- does not rewrite existing subtitles;
- private terms never sent to a provider without job consent.

### 90.7 Cross-project evidence library

Potential value:

- recall prior projects by transcript/claim;
- reuse verified editorial context;
- navigate long archives.

This requires a separate library owner, privacy settings, deletion semantics,
bounded index, source-availability handling and project-copy rules. It cannot
be inferred as authorized by current project search.

### 90.8 Learned procedure/template suggestions

The upstream generates skill drafts from repeated workflows. Taption should not
self-modify or generate agent skills in the shipping app. A later safer product
could suggest a **user-owned edit template** only when:

- multiple explicit user-approved receipts share a typed operation pattern;
- source-specific text/media is removed;
- the suggestion is a draft;
- the user names/saves it;
- applying it still creates a normal plan with current evidence/preconditions;
- deletion and privacy are explicit.

## 91. Implementation plan

Each phase is independently reviewable. Do not begin a later phase merely
because its types appear in this document.

### Phase 0 — owner decisions and feature registration

Deliver:

- approve product/internal names;
- approve the relation to Part II;
- select initial claim kinds and source binding strength;
- choose project history/compaction retention;
- decide whether frame pixels are retained in projects;
- approve receipt scope;
- register exact owners and focused tests in `CODEMAP.md`;
- update `FEATURE_BOUNDARIES.md` with the evidence/plan separation;
- create a topic branch/worktree and Draft PR.

Exit:

- no unresolved owner or persistence ambiguity;
- change allowlist matches one phase;
- no runtime code yet.

### Phase 1 — UI-free evidence policy

Create:

- frame rate/domain/range types;
- input/dependency binding types;
- signal and artifact-reference types;
- claim/status/revision/support types;
- stable explicit JSON codecs;
- canonical digest encoding;
- transition/currentness/terminal-support validation;
- bounds and unknown-version policy.

Tests:

- pure package tests only;
- no SwiftUI/UIKit/AppKit imports;
- deterministic golden encoding/digests;
- mutation/fuzz/property tests for ranges, bounds and transitions.

Exit:

- identical inputs produce identical digests;
- malformed/unknown data fails or preserves exactly as specified;
- no app/project integration.

### Phase 2 — transcript-health policy

Create:

- range normalization/union/intersection;
- coverage and gap metrics;
- health snapshot and issue codes;
- fixture-calibrated policy seam;
- attempt-comparison policy;
- provenance descriptor adapter.

Do not connect automatic rerun yet.

Tests:

- deterministic synthetic ranges;
- labeled Korean/English/mixed fixtures;
- sparse/no-speech/imported-caption cases;
- overlap/hallucinated-range/tail-truncation cases;
- backend/model-independent policy tests.

Exit:

- metrics are exact integer frames;
- status never reports word accuracy;
- thresholds remain configuration/policy artifacts.

### Phase 3 — managed ledger persistence

Create:

- `AgentEvidenceLedgerAsset` codec/migration;
- canonical current projection;
- bounded event retention/compaction;
- manifest binding;
- FCPXML writer/read integration;
- rollback snapshots;
- project copy/rename/archive/delete inclusion.

Tests:

- empty/missing/legacy/current/future/corrupt assets;
- save/reopen byte/digest parity;
- failed save rollback;
- manifest mismatch;
- project copy/rename/archive/delete;
- future-version preservation;
- compaction reference protection.

Exit:

- project truth opens even if evidence is unavailable;
- evidence data never escapes the managed project;
- save/reopen retains exact frames and IDs.

### Phase 4 — coordinator and existing-evidence adapters

Create:

- feature state/coordinator;
- immutable adapters for graph, transcript/decoder words, VAD, cut and speaker
  snapshots;
- stale-result/cancel/resource policy;
- diagnostics;
- transcript-health read-only UI state.

Tests:

- project/source/dependency change during each stage;
- cancel/close/background/task-expiry;
- memory/thermal behavior;
- exactly-once state publication;
- no main-actor I/O;
- disabled-state zero work.

Exit:

- read-only health audit works with no project mutation;
- current editor interaction remains unaffected.

### Phase 5 — candidate selection and native frame verification

Create:

- deterministic priority/dedup/budget selector;
- overview policy;
- exact-frame capture adapter;
- frame artifact cache;
- claim-review state and commit;
- Evidence Map read model.

Tests:

- candidate tie/dedup/displacement explanations;
- exact/approximate frame routes;
- orientation/crop/end-frame behavior;
- cache caps, concurrency, clear/store/lookup races;
- stale decode result rejection;
- long-project virtualization;
- cache clear retains ledger.

Exit:

- user can create/verify/correct/unresolve claims;
- save/reopen preserves claims and regenerates frames;
- filmstrip cannot terminally verify restricted claim kinds.

### Phase 6 — current-project search

Create:

- search document projection;
- Korean tokenizer/retriever spike and chosen policy;
- bounded derived index;
- search UI/navigation;
- rebuild/cancel/stale behavior.

Tests:

- Korean spacing/compound/name/mixed-language fixtures;
- index size/update/query performance;
- stale and deleted project behavior;
- corrupt index rebuild;
- project isolation.

Exit:

- every result resolves current IDs/ranges;
- no corpus-wide or remote index.

### Phase 7 — Part II plan grounding

Create:

- evidence binding in the existing plan codec;
- operation-to-grounding policy;
- currentness and support validator;
- plan-review evidence rows;
- correction-driven plan invalidation;
- alternative-plan presentation.

Tests:

- every operation/reason requirement;
- stale/missing/unresolved/corrected claims;
- unrelated dependency changes;
- continuous versus endpoint support;
- manual-edit noninterference;
- import hostile/unknown evidence pins;
- no plan mutation on evidence correction.

Exit:

- generated destructive plan cannot pass with missing/stale evidence;
- manual editing remains unchanged;
- one current plan schema remains.

### Phase 8 — boundary audit

Create:

- word/tail/breath/exact-cut issue policy;
- optional energy and visual metric adapters only when measured;
- proposal-only resnap output;
- seam review presentation/playback.

Tests:

- exact-cut priority;
- word interiors by language;
- VAD/readability edge cases;
- missing audio/frame evidence;
- proposals never mutate project;
- revalidation after selected proposal.

Exit:

- no boundary pass can run after or outrank the final exact-cut owner;
- physical audio review gate remains visible.

### Phase 9 — editorial handoff receipt

Create:

- stable receipt codec/digest;
- artifact hashing/companion inventory;
- FCPXML/SRT export integration;
- validator;
- share/export UI;
- receiving-tool evidence record.

Tests:

- deterministic receipt identity;
- generated date excluded from identity;
- any artifact byte change fails;
- manual/evidence-backed variants;
- weak/missing source binding;
- path/text/control-character sanitization;
- partial write, cancellation, destination replacement and rollback;
- project transfer/archive behavior.

Exit:

- “verifiable handoff” requires artifact plus validated receipt;
- Final Cut compatibility remains independently evidenced.

### Phase 10 — optional capabilities

One separate approval/feature boundary/PR series each:

- OCR;
- semantic audio events;
- EDL;
- OTIO;
- rhythm audit;
- reframe;
- user glossary;
- cross-project search;
- remote provider.

No combined “finish all upstream features” PR.

### 91.11 Developer start checklist

Before each implementation phase:

1. read current `AGENTS.md` and matching repository skills;
2. inspect live worktree and preserve unrelated changes;
3. confirm Part II/phase prerequisites actually exist;
4. read only closest `CODEMAP` owners and focused tests;
5. update feature boundaries before net-new code;
6. derive exact allowlist and branch/PR scope;
7. define stable schema/error/diagnostic names;
8. define cancellation, stale, memory and persistence ownership;
9. create the smallest pure proof first;
10. avoid UI/runtime/dependency work outside the phase.

## 92. Pull-request decomposition

Recommended PR sequence:

1. **Documentation and owner registration**
   `CODEMAP`, feature boundary and approved schema decisions.
2. **Evidence policy package**
   frame/binding/claim types, codecs, digest and pure tests.
3. **Transcript-health policy**
   calculations, fixtures, calibration report and pure tests.
4. **Evidence project asset**
   writer/reader/migration/manifest/archive tests.
5. **Read-only coordinator**
   current owner adapters, state, diagnostics and cancellation.
6. **Frame verification**
   candidate selector, exact capture, bounded cache and tests.
7. **Evidence UI/Map**
   native panels, timeline adapter, accessibility/localization.
8. **Current-project search**
   derived index, Korean retrieval, navigation and resource tests.
9. **Agent-plan grounding**
   Part II codec/validator/review integration.
10. **Boundary audit**
    proposal-only metrics and seam playback.
11. **Handoff receipt**
    FCPXML/SRT integration, validator and receiving-tool proof.

Each PR reports:

- requested item and changed owners/paths;
- schema/data impact;
- current behavior preserved;
- focused test names/counts;
- build/simulator/device evidence;
- evidence gaps;
- rollback boundary;
- unexpected dirty paths, if any.

Do not mix a new model, export format, cross-project search or provider into
these PRs.

## 93. Validation strategy

### 93.1 Policy-package tests

At minimum:

- frame range accepts exact valid bounds;
- rejects negative, zero, reversed, overflow and out-of-range values;
- rational FPS normalizes and preserves NTSC rates;
- canonical encoding is byte-stable;
- dictionary/input order cannot change digests;
- dates cannot change stable IDs;
- unknown/future enum fields follow the explicit compatibility policy;
- dependency currentness changes only for referenced owners;
- status transitions preserve revision history;
- terminal claims require modality-appropriate support;
- overview artifacts cannot satisfy verification-only requirements;
- unresolved/unobserved never becomes verified absence;
- zero count requires complete capable observation;
- grounding requirements are operation-specific.

### 93.2 Transcript-health tests

Cases:

- no speech;
- speech evidence unavailable;
- complete aligned recognition;
- truncated tail;
- missing middle island;
- leading omission;
- overlapping VAD/word ranges;
- words outside VAD;
- repeated/hallucinated output;
- imported caption without acoustic alignment;
- sparse speech;
- speaker overlap;
- mixed language;
- canceled/partial recognition;
- two repair attempts where high coverage is invalid;
- healthy coverage with incorrect text remains only a coverage result.

Fixture acceptance records precision/recall for catching material omission.
One threshold is not promoted from the upstream case study.

### 93.3 Ledger/persistence tests

- empty/missing ledger;
- encode/decode parity;
- save/reopen exact ID/frame/digest parity;
- every supported legacy migration;
- future version preserved and writes disabled;
- malformed JSON, duplicate keys/IDs, non-finite numbers, oversize arrays/text;
- manifest hash mismatch;
- project save failure rollback;
- concurrent save intent serialized;
- project copy/rename/archive/import/delete;
- source unavailable after reopen;
- compaction preserves referenced revisions;
- cache cleanup does not touch ledger;
- corrupt ledger cannot enable grounded plan/export.

### 93.4 Coordinator tests

- one immutable input binding per job;
- source/project/transcript/VAD/cut/speaker changes at each await;
- stale worker cannot publish;
- repeated cancel is idempotent;
- project close cancels;
- background expiration cancels;
- memory warning evicts frames, not claims;
- thermal state lowers/stops optional work;
- visible state published after internal cache update;
- no duplicate terminal state;
- app model bridge has no hidden job/cache state.

### 93.5 Candidate/capture tests

- stable priority/tie order;
- user/request candidate wins;
- exact boundary candidates included;
- dedup explains displaced candidates;
- budget exhaustion explicit;
- first/last frame;
- orientation, pixel aspect and crop;
- approximate decoder result rejected for exact proof;
- full-frame context available for crop;
- fine detail adjacent-frame policy;
- exact capture keyed to source revision;
- cache hit/miss and digest;
- simultaneous same/different key store;
- lookup/store/clear races;
- clear wins over earlier store;
- staging/orphan/malformed pruning;
- oversized admission rejected;
- main-actor heartbeat during decode/store contention.

### 93.6 Claim/review UI tests

- create hypothesis;
- verify with support;
- correct with previous revision;
- unresolved flow;
- stale badge after dependency change;
- unavailable source;
- dependent plan count/navigation;
- exact frame/timecode display;
- Dynamic Type;
- VoiceOver labels/order;
- keyboard/pointer/touch;
- reduced motion;
- status not color-only;
- focus restore after capture/save/cancel;
- localization key completeness and authored Korean copy.

### 93.7 Search tests

- Korean spacing variants;
- compound/name prefixes;
- mixed Korean/English;
- punctuation and Unicode width/case normalization;
- family ranking;
- exact project isolation;
- stale snapshot rejection;
- canceled build no publish;
- corrupt index clean rebuild;
- project delete/copy;
- maximum size/eviction;
- long-project p95 query and update timing.

### 93.8 Grounding tests

- every operation catalog case;
- current verified claim;
- unresolved/hypothesized/corrected/stale/unreadable claim;
- unknown claim ID/revision;
- unrelated revision change;
- target-range mismatch;
- endpoint/full-range differences;
- transcript versus subtitle meaning;
- VAD alone cannot authorize silence removal;
- user-approved human decision;
- evidence correction stales plan;
- regeneration creates a new plan;
- manual edit path ignores grounding;
- plan apply still requires all Part II preconditions/approval.

### 93.9 Boundary tests

- word-interior detection at exact frame;
- language packaging and merged/split words;
- exact-cut conflict/priority;
- VAD gap and intentional pause;
- missing outgoing/incoming frame;
- missing audio window;
- energy metric normalization;
- visual similarity false-positive fixture;
- threshold policy version;
- proposed resnap does not mutate project;
- proposed plan revalidates;
- no boundary processing after exact-cut finalizer.

### 93.10 Receipt/export tests

- stable semantic input -> stable receipt ID;
- generated timestamp differs without identity change;
- output byte mutation -> mismatch;
- missing/extra companion file;
- FCPXML + SRT + metadata inventory;
- manual export with nil evidence/edit;
- evidence-backed export with sorted pins;
- weak/unavailable source binding;
- stale claim blocks grounded receipt;
- unknown receipt version;
- malformed/oversize/non-finite/control characters;
- XML/comment injection;
- cancellation and staged write cleanup;
- destination collision and rollback;
- project/archive round trip;
- actual Final Cut import and round-trip comparison recorded separately.

### 93.11 Performance tests

Measure with representative short, long and 1,000+ subtitle/claim projects:

- disabled-state allocation/callback count;
- transcript health wall/CPU/memory;
- candidate selection;
- exact capture latency;
- overview memory peak;
- claim commit/save;
- ledger reopen/migration;
- index build/update/query;
- Evidence Map p95 render/update;
- grounding/boundary preflight;
- export plus hash/receipt.

Include:

- playback concurrently;
- touch/trackpad scrub concurrently;
- memory warning;
- serious thermal simulation where possible;
- cache contention with main-actor heartbeat;
- cancellation before every publication seam.

No performance PASS comes from simulator alone.

### 93.12 Physical-device gates

On supported iPad and iPhone classes:

- import/open representative 59.94/29.97/23.976 sources;
- run transcript health and inspect real uncovered range;
- play/scrub while analysis/index/capture runs;
- verify exact requested source frames;
- create/correct/unresolve claims;
- save, terminate, reopen and compare exact frames/digests;
- observe memory warning/large-project cache behavior;
- inspect Evidence Map touch/pointer/VoiceOver;
- create grounded plan and review every blocking warning;
- play audio seams on hardware;
- apply, undo, redo, save and reopen;
- export FCPXML/SRT/receipt;
- validate artifact/receipt bytes;
- import FCPXML into named Final Cut Pro version;
- preserve screen recording, device logs and measurement traces.

Physical behavior PASS requires direct observation. An installed app, static
screen or automation log alone is not sufficient.

## 94. Definition of done

### 94.1 Evidence correctness

- Every claim is bound to exact current inputs.
- Every time range is an exact half-open frame range.
- Signals and claims remain distinct.
- Terminal claims have valid modality-appropriate support.
- Stale/unavailable/unobserved states cannot appear verified.
- Corrections preserve history and stale dependent plans.
- Transcript health identifies coverage, not word accuracy.

### 94.2 Project and edit correctness

- Evidence never directly mutates canonical project meanings.
- Project save/reopen/archive/copy/rename/delete preserve the approved ledger
  semantics.
- Generated destructive edits enforce current grounding.
- Manual edits remain unaffected.
- One plan schema and one canonical transaction remain.
- Exact-cut and final-boundary priority remain unchanged.
- Apply produces one visible publication and one undo step.

### 94.3 Local-first and privacy correctness

- MVP has no network or new model.
- Cache/index/evidence storage is bounded and app owned.
- Logs contain no media/transcript/claim text or paths.
- Imported/provider content cannot execute instructions.
- Sensitive-trait/identity inference is absent.
- Cache clear cannot delete project truth.

### 94.4 Handoff correctness

- Artifact and companion hashes validate.
- Receipt stable identity is deterministic.
- Source/project/timeline/evidence/edit/export bindings are truthful.
- Manual/unverifiable limitations are explicit.
- Receiving-tool compatibility is supported by actual import evidence.
- Receipt is not described as a signature, C2PA or proof of authorship.

### 94.5 UX correctness

- Status and limitations are understandable without reading confidence scores.
- Evidence and affected edit range can be inspected quickly.
- Blocking evidence/stale warnings cannot be hidden.
- iPad/iPhone preserve project meaning.
- Accessibility and authored Korean localization pass.
- Timeline/trackpad/playback behavior is unchanged when the feature is closed.

### 94.6 Engineering correctness

- Owners are registered and app bridge is composition only.
- Pure package is UI-framework free.
- Async results have generation/stale/cancel handling.
- Project/cache publication is atomic.
- Bounds, migrations, errors and diagnostics are versioned.
- Focused tests, build, simulator and required physical gates pass separately.
- Changed paths match the approved phase allowlist.
- Rollback is deleting/disabling one bounded feature path, not reconstructing
  project truth.

## 95. Owner decisions required before implementation

1. **Product name:** `Evidence Review` and authored Korean label.
2. **Part II dependency:** build evidence first as standalone read-only, while
   keeping the future policy package compatible with Agentic Editing.
3. **Initial claim kinds:** recommended spoken content, visual state,
   on-screen text, speaker change, audio state and editorial context.
4. **Human gate:** recommended user confirmation for every provider-authored
   semantic claim in MVP.
5. **Source binding:** when a full content digest is mandatory versus managed
   asset/stable resource identity.
6. **History retention:** maximum revisions and compaction policy.
7. **Evidence pixels:** recommended regenerable cache only, not project asset.
8. **Current-project search:** whether it enters the first public slice.
9. **Evidence Map:** existing timeline lane versus global-canvas overlay.
10. **Transcript repair:** read-only diagnosis first is recommended; explicit
    rerun preview later.
11. **Receipt:** default off or on for FCPXML export; recommended opt-in until
    receiving-tool workflow is proven.
12. **Receipt label:** avoid implying signature/authenticity.
13. **Plan grounding:** which generated operation reasons require full-range
    support versus endpoint/human review.
14. **Cross-project index:** recommended not approved in MVP.
15. **OCR/audio events/faces:** recommended separate later proposals; face
    identity remains excluded.
16. **EDL/OTIO/beat/reframe:** each remains separate product scope.
17. **Remote provider:** recommended absent until local read-only feature is
    complete and measured.
18. **Public claims:** choose only after semantic-quality, device and
    receiving-tool evidence exists.

Until decided, implementation uses the conservative recommendation in this
document and does not silently widen scope.

## 96. Upstream-to-Taption traceability

| Upstream source area | Observed mechanism | Taption target | Copy/dependency policy |
|---|---|---|---|
| `ingest.py` | transcript coverage and one repair | frame-native Transcript Health | independent policy; existing speech runtime |
| `revision.py` | source/transcript/timing content bindings | component evidence input binding | independent stable codec |
| `temporal.py` | half-open PTS/time base | half-open integer source/timeline frames | Taption frame truth wins |
| `checkpoint_schema.py` | hypothesis/verify/correct states | immutable claim revisions | independent generalized schema |
| `verification.py` | modality/resolution support checks | terminal-support validator | independent policy |
| `capture.py` / `image_*` | causal, tracked exact frames | native AVFoundation artifact refs | no Python/FFmpeg |
| `filmstrip.py` | bounded overview | device-aware native overview | constants remeasured |
| `keyframes.py` | budgeted explained selection | deterministic candidate policy | independent algorithm |
| `scenes.py` | placement candidates | Taption Cut Analysis snapshot | reuse current owner |
| `highlights.py` | energy candidates | waveform evidence candidate | no highlight truth |
| `audio_events.py` | learned event cues | later native signal | separate model audit |
| `ocr.py` | on-screen text cues | later Vision candidate | separate privacy/capability |
| `faces.py` | face locations | later presence cue only | identity excluded |
| `diarize.py` | speaker turns before dependent facts | current speaker revision binding | no new diarization runtime |
| `ask*.py` | narrow typed partial answer | finite local evidence queries | independent intents |
| `sequence_schema.py` | grounded edit decisions | Part II `TaptionEditPlan` | reject duplicate sequence ledger |
| `sequence_grounding.py` | checkpoint pins and drift | evidence binding/grounding verdict | independent operation policy |
| `boundary_eval.py` | word/audio/visual warnings | frame-native boundary audit | thresholds remeasured |
| `beats.py` / `beat_audit.py` | beat grid and snap proposal | separate rhythm audit | no 40 ms default |
| `reframe.py` | speaker ROI pan/split | separate crop/reframe feature | not Evidence MVP |
| `export.py` | EDL/OTIO/FCPXML receipt | FCPXML/SRT Taption receipt first | no OpenTimelineIO dependency now |
| `decoded_timing.py` | decoded-CFR gate | current frame contract/export preflight | receiving-tool proof remains |
| `search.py` | persistent word/trigram FTS5 | native current-project search spike | no corpus DB initially |
| `story_projection.py` | both ledgers on one timeline | native Evidence Map | reuse timeline mapping |
| `wiki.py` / `view.py` | HTML/Markdown projections | rejected shipping surface | native app UI |
| `glossary.py` | recurring corrections -> hotwords | later user-owned glossary | no silent global learning |
| `skillgen.py` | recurring procedures -> skill draft | optional user template concept only | no self-modifying app |
| `workspace_lock.py` | filesystem leases | actors/coordinators/project writer | no lock port |
| `gc.py` | dry-run, regenerable categories | cache report and exact deletion | preserve project truth |
| `runtime_config.py` | device/runtime profiles | current resource policy | no duplicated settings |
| `proc.py` | deadlines/cancellation | Swift structured concurrency | no subprocess surface |

## 97. Primary references and pinned audit state

Primary upstream references:

- [timecode-agent repository](https://github.com/mupozg823/timecode-agent)
- [Public README](https://github.com/mupozg823/timecode-agent/blob/main/docs/public/README.md)
- [Architecture](https://github.com/mupozg823/timecode-agent/blob/main/docs/ARCHITECTURE.md)
- [Agent Skill](https://github.com/mupozg823/timecode-agent/blob/main/skill/SKILL.md)
- [Output handoff workflow](https://github.com/mupozg823/timecode-agent/blob/main/skill/references/output-handoff.md)
- [Verification workflow](https://github.com/mupozg823/timecode-agent/blob/main/skill/references/verification-toolbox.md)
- [Research comparison](https://github.com/mupozg823/timecode-agent/blob/main/docs/RESEARCH.md)
- [MIT License](https://github.com/mupozg823/timecode-agent/blob/main/LICENSE)

Pinned audit:

| Item | Value |
|---|---|
| Repository | `mupozg823/timecode-agent` |
| Release/tag | `v0.4.0` |
| Commit | `02f7c5a9ce1c09b4ba49177d2a4dc8e9ee1bbc03` |
| Commit date | 2026-08-07T07:36:38+09:00 |
| Package version | 0.4.0 |
| Declared source license | MIT |
| Python requirement | >=3.12,<3.13 |
| Tracked files | 145 |
| Python modules | 100 |
| Python source lines | 23,323 |
| Tracked tests | 0 |
| CI at pinned commit | Ubuntu/macOS wheel install + CLI smoke |

The pinned commit, not the moving `main` branch, is the reproducible source for
this analysis. If implementation begins after upstream changes, review the
delta separately; do not silently promote new code or claims into this
specification.

## 98. Final implementation rule

Implement **evidence-bounded review**, not a clone of timecode-agent:

```text
current Taption truth
  -> current component revisions
  -> cheap placement signals
  -> minimum decision-changing verification
  -> immutable supported claim revisions
  -> current evidence snapshot digest
  -> existing typed edit plan and human review
  -> one canonical Taption transaction
  -> validated artifact and truthful receipt
```

Reject any implementation that:

- makes seconds the canonical edit domain;
- lets evidence rewrite source/transcript/subtitle/clip truth;
- treats model confidence, sparse sampling or readiness score as proof;
- stores an unbounded second edit ledger;
- duplicates current STT, VAD, cut, speaker, cache or timeline ownership;
- applies a generated edit without current preconditions and review;
- lets a boundary heuristic outrank exact cut;
- hides missing/unobserved/stale evidence;
- performs decode/hash/index/file work on the interaction hot path;
- uploads media or transcript without explicit scoped consent;
- copies the upstream Python runtime or dependencies into Taption;
- describes a receipt as a signature or a generated file as compatible without
  receiving-tool evidence.

# Taption Applied Ideas — Master Implementation Plan

> Covers Parts I–III as one executable program
> Plan status: implementation-ready sequencing; no model, dependency, remote
> provider, public product name, release, or automatic edit is approved by this
> plan
> Default first code slice: **EVD-001 — UI-free evidence policy**
> Default independent second track: **VTX-001 — pure voice contracts and fake
> engine**

## 99. Purpose and authority

This part turns the three detailed proposals into one dependency-ordered
development plan. A future implementer should be able to start from this file,
identify the next bounded task, derive its edit allowlist, implement it, and
produce the required evidence without reconstructing the research.

The detailed feature contracts remain in:

| Part | Sections | Product boundary |
|---|---:|---|
| I | 1–28 | Voice Transformation |
| II | 29–63 | Agentic Editing and declarative edit plans |
| III | 64–98 | Evidence Ledger, transcript health, grounding and handoff |
| IV | 99 onward | Integrated execution order, task cards and gates |

This document is a development proposal, not a substitute for live repository
truth. At implementation time, authority is resolved in this order:

1. current owner request;
2. live `AGENTS.md` and matching repository skills;
3. current product contracts, `FEATURE_BOUNDARIES.md`, `CODEMAP.md`, validation
   and version rules;
4. current source, tests and current-session evidence;
5. this implementation plan;
6. the upstream repositories, which are research evidence only.

If a live owner or path differs from this plan, stop before editing that owner,
update the phase allowlist from current `CODEMAP.md`, and preserve the product
contract expressed here. Do not create a compatibility shim merely to retain a
proposed filename.

### 99.1 Fast-start answer

Unless a later owner request selects another bounded task, begin as follows:

1. execute `FND-001` as a documentation/ownership PR;
2. execute `EVD-001` as the first source PR;
3. execute `EVD-002` before any automatic transcript repair;
4. add `AED-001` only after `EVD-001` has established the shared UI-free
   package boundary;
5. `VTX-001` may proceed independently because it uses
   `TaptionSpeechPolicy`, not the agent policy package;
6. do not start a real voice engine, remote planner, live automation bridge,
   OCR, face analysis, cross-project index or new export format without a new
   explicit owner decision.

### 99.2 What “IDEA.md only” means

This file contains the intended architecture, ordering, task definitions,
acceptance rules and stop conditions. The implementer still must inspect live
source before editing because file ownership, active changes and SDK behavior
can drift. Reading old handoffs or Git history is not required unless current
source and tests cannot resolve a question.

The minimum live bootstrap is:

```bash
cd "/Users/u_mo_c/Documents/taption studio"
git status --short --branch
git rev-parse HEAD
rg -n "AgenticEditing|Evidence|VoiceTransformation" \
  docs/project_reference/CODEMAP.md \
  docs/project_reference/FEATURE_BOUNDARIES.md \
  docs/planning_queue/ACTION_ITEMS.md
```

Then read the matching repository skills, the exact task card below, the
referenced detailed sections, and only the closest owners/tests from
`CODEMAP.md`.

## 100. Integrated product boundary

The three proposals are related but remain separate features:

- **Evidence** observes and records bounded support for claims. It never edits
  source, subtitles, clips, speakers or project timing.
- **Agentic Editing** turns a brief plus current evidence into a typed draft,
  validates and previews it, and applies one explicitly accepted canonical
  transaction.
- **Voice Transformation** creates a new validated audio alternative. It does
  not use the edit-plan runtime, change subtitle truth, or reuse a recognition
  speaker profile as a voice model.

The only shared new code boundary between Evidence and Agentic Editing is the
UI-free `TaptionAgentEditingPolicy` package. Voice Transformation stays in the
existing speech policy and speech runtime ownership. They may share immutable
project/source identifiers through adapters, never a job coordinator, cache,
provider registry or persistence state machine.

```mermaid
flowchart TD
    FND["FND-001: owners and feature boundaries"]
    E1["EVD-001: evidence policy"]
    E2["EVD-002: transcript health"]
    E3["EVD-003: ledger persistence"]
    E4["EVD-004: read-only coordinator"]
    E5["EVD-005: native verification UI"]
    A1["AED-001: edit-plan schema"]
    A2["AED-002: project snapshot"]
    A3["AED-003: preview and transaction"]
    A4["AED-004: review UI"]
    A5["AED-005: deterministic planner"]
    G1["INT-001: evidence grounding"]
    R1["INT-002: handoff receipt"]
    V1["VTX-001: pure policy and fake engine"]
    V2["VTX-002: fake pipeline and project asset"]
    V3["VTX-003: fake-engine UI"]
    V4["VTX-004: inert model lifecycle"]
    V5["VTX-005: candidate engine gate"]
    V6["VTX-006: offline MVP"]

    FND --> E1 --> E2 --> E3 --> E4 --> E5
    E1 --> A1 --> A2 --> A3 --> A4 --> A5
    E4 --> G1
    A3 --> G1 --> R1
    FND --> V1 --> V2 --> V3
    V2 --> V4 --> V5 --> V6
```

### 100.1 Critical-path rule

`TaptionAgentEditingPolicy` is one owner. `EVD-001` and `AED-001` must not be
implemented concurrently in separate worktrees because both establish package
types and canonical encoding. Land `EVD-001` first, then derive `AED-001`
against its current public API.

Voice work may be developed separately only when its branch/worktree and paths
are disjoint. No parallel task may edit timeline core, project writer, shared
localization output or `ContentViewModel` at the same time.

### 100.2 No umbrella runtime

Do not create an `IdeasEngine`, general AI coordinator, global agent cache,
shared background-job singleton or combined model registry. Each feature owns
its own lifecycle and exposes typed immutable packets to the app composition
layer.

## 101. Conservative defaults and approval gates

The following defaults let pure and fake-runtime work proceed without making
unapproved product decisions. They are fail-closed defaults, not public product
approval.

| Area | Conservative implementation default | Work blocked without approval |
|---|---|---|
| Evidence name | Internal `Evidence Review`; shipping label unresolved | Public navigation/copy freeze |
| Evidence claims | spoken content, visual state, on-screen text, speaker change, audio state, editorial context | New semantic claim classes |
| Evidence verification | human confirmation for provider-authored semantic claims | Automatic terminal verification |
| Evidence pixels | regenerable bounded cache; references in project | Persisting frame pixels in project |
| Transcript health | diagnosis only | Automatic recognition rerun or replacement |
| Search | current project only, later slice | Cross-project/corpus index |
| Agent plan application | whole validated plan, explicit review, one undo | Row-by-row partial commit or auto-apply |
| Agent planner | deterministic local rules first | Remote/generative provider |
| Portable exchange | typed data only, no media by default | Local socket, script or executable bridge |
| Voice input | existing managed Voice Clip only for the fake slice | Microphone/live path or arbitrary external model |
| Voice model | inert signed test package; no inference | Downloadable or real model catalog |
| Voice engine | deterministic fake engine | Any production inference runtime |
| Selected speaker | preserve original; defer | Speaker-mask conversion |
| Voice output | new alternative; never source replacement | Multi-lane export or source overwrite |
| Export receipt | opt-in companion, not a signature | Default-on/public compatibility claim |
| Network | absent and unnecessary | Any upload or provider session |
| Release | internal feature flags default off | Public enablement, TestFlight or App Store upload |

### 101.1 Mandatory stop conditions

Stop the current task before editing if any of the following becomes necessary:

- a path outside the task allowlist or a second `CODEMAP` owner;
- a breaking project schema or inability to preserve unknown future data;
- new model weights, runtime, SDK, dependency or network endpoint;
- automatic mutation, automatic evidence acceptance or source replacement;
- new bottom-menu identity or a public product name;
- a new export format or receiving-tool compatibility claim;
- direct file deletion outside a feature-owned managed cache;
- main-actor media/model/file work or a lock reachable from a 240 Hz input
  callback;
- ambiguity that changes stored user data, privacy scope or license posture.

Report the exact decision and proposed paths instead of silently selecting a
wider design.

## 102. Execution discipline

### 102.1 One task, one bounded change set

Every task ID below is one reviewable change set. A normal source task uses an
isolated topic branch/worktree and Draft PR. Direct `main` work, staging,
commit, push, merge, device installation and external upload require the
owner's explicit request.

Before the first edit:

1. verify the worktree and active SHA;
2. locate the current owner and focused tests;
3. state the exact path/symbol allowlist;
4. preserve all unrelated dirty paths;
5. confirm the prerequisite task through current source, not this table alone;
6. define the smallest test that can fail for the requested behavior.

### 102.2 Implementation rules shared by every task

- Canonical timing remains integer half-open frame ranges with rational FPS.
- Derived data carries project, source and relevant component revisions.
- Late, canceled or stale results cannot publish.
- File publication is staged, validated and atomic.
- Project mutation produces one visible publication, one undo record and one
  save boundary.
- During gestures, transient visible state updates every input frame and
  durable state commits once on release.
- No new work may consume or block the timeline's 240 Hz interaction path.
- `ContentViewModel` composes owners and routes typed intents; it does not own a
  new feature state machine, codec, cache or job registry.
- Disabled features perform zero decode, indexing, hashing, model loading or
  background scheduling.
- User-visible and accessibility strings use the localization pipeline with
  authored English and Korean.

### 102.3 Evidence lanes

Keep these results separate in every task report:

1. source/static validation;
2. named package or unit tests with exact counts;
3. app build;
4. simulator behavior;
5. connected-device install and version readback;
6. physical observation, screen recording and device logs;
7. export/receiving-tool proof;
8. App Store/TestFlight state.

Passing an earlier lane never implies a later lane.

## 103. Master work breakdown

The task IDs below are stable planning identifiers for this document. If an
approved repository feature ID is later assigned, record the mapping in
`ACTION_ITEMS.md` rather than renaming persisted schemas or diagnostics.

| Order | ID | Outcome | Prerequisite | Default state |
|---:|---|---|---|---|
| 1 | FND-001 | Register owners, boundaries, names and phase-zero decisions | owner says execute | READY |
| 2 | EVD-001 | UI-free evidence schema, ranges, bindings, claims and digests | FND-001 | PLANNED |
| 3 | EVD-002 | Exact frame-native transcript-health diagnosis | EVD-001 | PLANNED |
| 4 | AED-001 | UI-free edit-plan schema and hostile-input validator | EVD-001 | PLANNED |
| 5 | VTX-001 | Voice pure policy, fake engine and immutable request identity | FND-001 | PLANNED |
| 6 | EVD-003 | Managed evidence-ledger project asset and migration | EVD-001 | PLANNED |
| 7 | AED-002 | Canonical project snapshot and fingerprint adapter | AED-001 | PLANNED |
| 8 | VTX-002 | Fake pipeline, job lifecycle, validator/publisher and project asset | VTX-001 | PLANNED |
| 9 | EVD-004 | Read-only coordinator using current transcript/VAD/cut/speaker truth | EVD-002, EVD-003 | PLANNED |
| 10 | AED-003 | Deterministic preview and atomic transaction engine | AED-001, AED-002 | PLANNED |
| 11 | VTX-003 | Full localized fake-engine user flow | VTX-002 | PLANNED |
| 12 | EVD-005 | Candidate selection, exact frame verification and Evidence review UI | EVD-004 | PLANNED |
| 13 | AED-004 | Unified imported/local-plan review UI and thin app bridge | AED-003 | PLANNED |
| 14 | AED-005 | Deterministic local planners | AED-004, current evidence adapters | PLANNED |
| 15 | INT-001 | Evidence-bound generated-plan validation and invalidation | EVD-005, AED-003 | PLANNED |
| 16 | EVD-006 | Bounded current-project search and Evidence Map | EVD-005 | DEFERRED |
| 17 | INT-002 | Editorial handoff receipt for existing FCPXML/SRT exports | INT-001 | DEFERRED |
| 18 | VTX-004 | Safe inert model package lifecycle | VTX-002 | PLANNED |
| 19 | VTX-005 | Separate candidate-engine license/device feasibility gate | VTX-004 | BLOCKED BY APPROVAL |
| 20 | VTX-006 | Offline real-engine Voice Transformation MVP | accepted VTX-005 | BLOCKED |
| 21 | AED-006 | Portable context/edit-plan import/export | AED-004 | DEFERRED |
| 22 | REL-001 | Release/version/build/install/device matrix for an approved slice | source slice complete | BLOCKED BY APPROVAL |

The default critical path is `FND-001 -> EVD-001 -> EVD-002 -> EVD-003 ->
EVD-004 -> EVD-005 -> INT-001`. This yields useful read-only product behavior
and safe grounding before any AI-generated mutation.

## 104. Foundation task card

### FND-001 — Owner registration and decision freeze

**Outcome**

The repository knows exactly which owner holds state, coordination, runtime,
persistence, resource arbitration, UI composition and focused tests for the
first Evidence, Agentic Editing and Voice Transformation slices.

**Allowed document targets**

- `docs/project_reference/FEATURE_BOUNDARIES.md`;
- `docs/project_reference/CODEMAP.md`;
- `docs/planning_queue/ACTION_ITEMS.md` only for approved durable unfinished
  outcomes;
- the applicable product contract only if the owner approves public behavior;
- this file only when a planning decision changes.

**Implementation checklist**

1. Record `TaptionAgentEditingPolicy` as the only UI-free plan/evidence policy
   package.
2. Register Evidence state/coordinator/persistence/cache/UI owners from section
   70.
3. Register Agentic Editing snapshot/preview/transaction/UI owners from section
   37.
4. Register Voice Transformation owners from section 8.
5. Freeze the first source PRs to `EVD-001` and `VTX-001`; do not approve a
   runtime/model/provider by implication.
6. Map any repository feature IDs to the task IDs in section 103.
7. Record the conservative defaults in section 101 or explicit owner
   replacements.

**Proof**

- documentation validation passes;
- each path maps to exactly one owner and focused test family;
- no app source, version or release note changes;
- later task allowlists can be derived without guessing.

**Rollback**

Revert the bounded documentation entries. No project or user data exists.

## 105. Evidence task cards

### EVD-001 — UI-free evidence policy

**References:** sections 64, 70, 72–76, 86–89, 91 Phase 1, 93.1.

**Outcome**

A pure Swift package can encode, digest and validate exact frame ranges,
component bindings, evidence signals, artifact references and immutable claim
revisions without app or project dependencies.

**Proposed allowlist**

```text
ios/Packages/TaptionAgentEditingPolicy/Package.swift
ios/Packages/TaptionAgentEditingPolicy/Sources/TaptionAgentEditingPolicy/
ios/Packages/TaptionAgentEditingPolicy/Tests/TaptionAgentEditingPolicyTests/
```

Only create files required by this task. Do not scaffold later plan, provider,
UI or project modules.

**Implementation checklist**

1. Add rational FPS and non-empty half-open frame range types with checked
   arithmetic.
2. Add project/source/component revision bindings and binding-strength rules.
3. Add typed signal/artifact references with explicit bounded payloads.
4. Add claim ID, kind, status, revision, support and terminal-support policy.
5. Add currentness/staleness and legal state-transition validation.
6. Add stable explicit `Codable` representation and canonical digest input;
   never depend on dictionary iteration, locale or floating-point text.
7. Define schema version, bounds and unknown-version behavior.
8. Keep all types `Sendable` values and prohibit UI/media/project imports.

**Tests written with the implementation**

- valid/invalid/overflow ranges and NTSC rational rates;
- canonical byte stability under input/dictionary reordering;
- every legal and illegal claim transition;
- terminal-support restrictions by claim kind/artifact role;
- missing, stale, weak and mismatched bindings;
- string/array/count/byte bounds and hostile decode corpus;
- unknown schema and preserved extension behavior where explicitly allowed;
- package source scan proving no SwiftUI/UIKit/AppKit/AVFoundation import.

**Exit**

- identical semantic input always produces identical canonical bytes/digest;
- malformed or unsupported data fails closed without a trap or unbounded
  allocation;
- package tests pass with named counts;
- no app, project persistence, UI or media decoding path changed.

**Rollback**

Remove the new package boundary. No project schema has been written.

### EVD-002 — Transcript Health

**References:** sections 77, 87, 88, 91 Phase 2, 93.2.

**Outcome**

A pure policy reports transcript coverage, gaps and structural risk in exact
frames. It never claims word accuracy and never mutates or reruns recognition.

**Allowlist**

```text
ios/Packages/TaptionAgentEditingPolicy/Sources/TaptionAgentEditingPolicy/
  Evidence/TranscriptHealth/
ios/Packages/TaptionAgentEditingPolicy/Tests/TaptionAgentEditingPolicyTests/
  TranscriptHealth*Tests.swift
```

**Implementation checklist**

1. Normalize and union speech, transcript-word and subtitle ranges.
2. Compute speech-covered, speech-missing, transcript-only, head/tail gap and
   suspicious overlap metrics with integer frames.
3. Carry backend/model/language provenance as descriptors, not policy branches.
4. Return stable issue codes, measurements and confidence limits.
5. Add an injected threshold policy seam; do not hard-code benchmark guesses as
   universal truth.
6. Compare recognition attempts without automatically replacing canonical
   subtitles.

**Fixture matrix**

- Korean, English and mixed speech;
- short/long silence, no speech and sparse speech;
- imported captions without decoder words;
- tail truncation, head truncation, internal holes and hallucinated spill;
- overlaps, empty words, out-of-source ranges and stale provenance;
- differing FPS and exact end-frame behavior.

**Exit**

- every result is deterministic and frame-native;
- UI language can say “coverage risk” but cannot imply transcript truth;
- no STT/VAD/runtime/model lifecycle change;
- automatic repair remains absent.

### EVD-003 — Managed ledger persistence

**References:** sections 74–76, 83, 88, 91 Phase 3, 93.3.

**Outcome**

Evidence claim history and its current projection survive save/reopen inside
the managed Taption project while project truth remains usable if the evidence
asset is missing, future, stale or corrupt.

**Proposed allowlist**

```text
ios/Taption/Core/Common/Project/AgentEvidenceLedgerAsset.swift
current project writer/reader narrow evidence adapters selected by CODEMAP
ios/TaptionTests/Core/AgentEvidenceLedgerAssetTests.swift
focused current project persistence/import/export tests
```

**Implementation checklist**

1. Store bounded immutable revisions plus a deterministic current projection.
2. Bind the asset to project/source/component identities and manifest entries.
3. Define explicit schema migration and future-version preservation.
4. Compact only revisions that are not referenced by current claims, plans or
   receipts.
5. Include the asset in copy, rename, archive, transfer and delete semantics.
6. Stage and atomically publish project changes; a failed save restores the
   previous complete project.
7. Keep frame pixels and derived indexes outside the project asset.

**Tests**

- missing, empty, legacy, current, future and corrupt asset;
- save/reopen canonical digest and exact-frame parity;
- failed/partial save and rollback;
- manifest mismatch and stale source binding;
- compaction with referenced revisions;
- project copy/rename/archive/delete and unknown-data preservation.

**Exit**

- evidence failure cannot prevent opening canonical project truth;
- no sidecar is written beside source media;
- project operations cannot orphan managed evidence;
- a complete rollback boundary is documented.

### EVD-004 — Read-only analysis coordinator

**References:** sections 69–73, 77–79, 87–89, 91 Phase 4, 93.4.

**Outcome**

A feature-owned coordinator consumes immutable current snapshots from existing
media, transcript, VAD, cut and speaker owners and publishes Transcript Health
state without project mutation.

**Proposed allowlist**

```text
ios/Taption/Core/Release/AgenticEditing/EvidenceAnalysisCoordinator.swift
ios/Taption/Core/Release/AgenticEditing/Evidence*SnapshotAdapter.swift
ios/Taption/UI/Release/Features/AgenticEditing/Evidence/
  TranscriptHealthPresentationState.swift
ios/Taption/UI/Release/ContentViewModel+AgenticEditing.swift
matching focused coordinator and source-contract tests
```

The exact adapter filenames must be narrowed from live owners. Do not move or
rewrite STT, VAD, cut, speaker or timeline code.

**Implementation checklist**

1. Capture one immutable job input with project/source/component generations.
2. Prioritize foreground editing over analysis.
3. Cancel on project close, replacement, task expiry and explicit user intent.
4. Reject late results when any relevant generation changes.
5. Publish immutable display state; the app bridge only composes and routes.
6. Emit content-free structured stage, stale and performance diagnostics.
7. Prove the disabled state schedules no work.

**Tests**

- change every input generation during every stage;
- cancellation, background, close and retry;
- exactly-once current-state publication;
- no main-actor file/hash/decode work;
- zero-work disabled state;
- 1,288-subtitle project budget and editor-interaction coexistence.

**Exit**

- read-only health results appear without modifying project content;
- active timeline/playback/trackpad behavior is unchanged;
- simulator proof remains distinct from physical 240 Hz observation.

### EVD-005 — Exact native verification and Evidence Review UI

**References:** sections 74, 78–79, 82, 85, 87–89, 91 Phase 5, 93.5–93.6.

**Outcome**

The user can inspect minimum decision-changing native frames, mark claims
verified/corrected/unresolved, and reopen the project with the same evidence
history.

**Proposed allowlist**

```text
ios/Taption/Core/Release/AgenticEditing/EvidenceFrameCaptureAdapter.swift
ios/Taption/Core/Release/AgenticEditing/Evidence/
ios/Taption/UI/Release/Features/AgenticEditing/Evidence/
Language/screens/agent_editing.json
generated localization resources only through build_localization.py
matching package/core/UI/accessibility tests
```

**Implementation checklist**

1. Select candidates deterministically with reason, priority, dedup and budget.
2. Request exact source frames through the current native frame owner.
3. Validate orientation, crop, frame identity and end-frame behavior.
4. Cache regenerable pixels with byte/count caps and generation-aware keys.
5. Serialize store/lookup/clear safely without holding a root/file lock during
   large copy or blocking main actor.
6. Make every human decision a new immutable claim revision.
7. Keep verified/corrected/unresolved visible without relying only on color.
8. Virtualize long lists and jump to the exact timeline range.

**Exit**

- restricted claims cannot be terminally verified by a sparse overview alone;
- stale frames/results cannot update current claims;
- cache clear retains project ledger truth;
- iPad/iPhone, VoiceOver, Dynamic Type, all themes and authored Korean pass;
- exact physical frame identity remains a device/runtime gate.

### EVD-006 — Current-project search and Evidence Map

This deferred task follows sections 82, 90.7, 91 Phase 6 and 93.7. It may
begin only after EVD-005 is stable. The first release is current-project only,
uses a bounded regenerable derived index, resolves results back to current IDs
and frames, and has Korean/English/mixed retrieval fixtures. Cross-project
search, global learning and remote indexing require separate approval.

## 106. Agentic Editing task cards

### AED-001 — UI-free edit-plan schema and validator

**References:** sections 37–42, 48, 51, 55–57 Phase 1, 56.1–56.3.

**Outcome**

The shared policy package can decode an untrusted typed edit plan, enforce
capabilities/preconditions/limits/dependencies and return a deterministic
validation report without importing app or project models.

**Allowlist**

```text
ios/Packages/TaptionAgentEditingPolicy/Sources/TaptionAgentEditingPolicy/
  AgentEdit*.swift
ios/Packages/TaptionAgentEditingPolicy/Tests/TaptionAgentEditingPolicyTests/
  AgentEdit*Tests.swift
```

**Implementation checklist**

1. Reuse EVD-001 exact frame/binding primitives; do not define parallel types.
2. Add versioned plan envelope, sections, operations, targets, preconditions,
   impact, capabilities, dependency graph and limits.
3. Approve only the initial operation catalog selected in FND-001.
4. Canonicalize and validate without executing provider text or code.
5. Reject duplicate keys/IDs, cycles, unknown executable fields, archive bombs,
   unbounded data, project mismatch and unsupported versions.
6. Make validation order and failure codes deterministic.

**Tests**

- golden round-trip/canonical bytes;
- every operation and target variant;
- dependency ordering/cycle/duplicate/idempotency cases;
- malicious and oversized fixtures;
- current/stale/mismatched project preconditions;
- fuzz/property decode without trap or unbounded allocation;
- UI-framework and provider dependency source scans.

**Exit**

- provider/imported/local plans use the same validator;
- no plan can mutate project state;
- the package remains deterministic and UI-free.

### AED-002 — Canonical project snapshot and fingerprint

**References:** sections 39, 42–44, 48, 53, 57 Phase 2, 56.4.

**Outcome**

Thin adapters produce a portable immutable snapshot and semantic fingerprint
from current canonical owners without creating a second mutable document.

**Proposed allowlist**

```text
ios/Taption/Core/Common/Project/AgentProjectSnapshotAdapter.swift
ios/Taption/Core/Common/Project/AgentProjectFingerprint.swift
ios/Taption/Core/Common/Project/AgentEditReceiptStore.swift
matching focused project snapshot/persistence tests
```

**Implementation checklist**

- project/source/FPS, clip, subtitle, chapter, marker, style and speaker IDs;
- exact frame ranges and only approved portable metadata;
- explicit inclusion/exclusion rules for semantic fingerprinting;
- current-ID resolution without retaining mutable model objects;
- snapshot generation off the interaction hot path;
- receipt metadata only; provider rationale excluded by default.

**Exit**

- identical canonical state yields an identical fingerprint;
- a semantic edit invalidates the relevant snapshot;
- selection/playhead-only changes follow the explicit non-invalidating policy;
- save/reopen and migration tests pass.

### AED-003 — Deterministic preview and atomic transaction

**References:** sections 41–46, 53, 55, 57 Phase 3, 56.5–56.7.

**Outcome**

An approved plan is preflighted against current state, previewed using the same
operation semantics, and committed as one canonical transaction or not at all.

**Proposed allowlist**

```text
ios/Taption/Core/Release/AgenticEditing/AgentEditCoordinator.swift
ios/Taption/Core/Release/AgenticEditing/AgentEditPlanPreflight.swift
ios/Taption/Core/Release/AgenticEditing/AgentEditPreviewEngine.swift
ios/Taption/Core/Release/AgenticEditing/AgentEditTransaction.swift
ios/Taption/Core/Release/AgenticEditing/AgentEditOperationExecutor.swift
ios/Taption/Core/Release/AgenticEditing/AgentEditCommitReceipt.swift
ios/Taption/Core/Release/AgenticEditing/AgentEditDiagnostics.swift
focused existing NLE/subtitle/chapter/style integration tests
```

**Implementation order**

1. subtitle text/timing and chapter operations;
2. navigation-only suggestions;
3. selected clip split/trim/delete/move;
4. silence-gap and boundary operations;
5. style/speaker assignment only if included in schema v1;
6. export presets only under later separate scope.

**Required transaction proof**

- preconditions rechecked immediately before commit;
- preview and commit share executors/timing math;
- failure injection at every operation rolls back the whole plan;
- cancellation before commit leaves no mutation;
- commit publishes the post-cache state synchronously;
- one plan equals one undo record and one save boundary;
- undo/redo/save/reopen preserve exact frames and IDs;
- manual edits remain available and are never silently overwritten.

**Exit**

All enabled operation types pass focused integration tests. Partial success is
not an accepted state.

### AED-004 — Review UI and app composition

**References:** sections 45, 47–49, 51, 57 Phases 4–5, 56.8.

**Outcome**

Imported plans and deterministic local plans share one native review surface.
Nothing applies until the user sees impact/staleness/evidence and explicitly
accepts.

**Proposed allowlist**

```text
ios/Taption/UI/Release/Features/AgenticEditing/
ios/Taption/UI/Release/ContentViewModel+AgenticEditing.swift
Language/screens/agent_editing.json
generated localization resources only through build_localization.py
matching UI, accessibility and source-contract tests
```

**UI states**

`draft`, `analyzing`, `ready`, `stale`, `invalid`, `previewing`, `applying`,
`applied`, `failed` and `canceled`.

**Exit**

- every operation shows target, frame impact, rationale/evidence state and
  acceptance consequence;
- stale/invalid plans cannot expose an active Apply action;
- compact iPhone and regular iPad preserve project meaning;
- VoiceOver, keyboard/trackpad, reduced motion, Dynamic Type, all themes and
  long Korean/English copy pass;
- the app bridge contains no provider/job/cache/codec/operation algorithm.

### AED-005 — Deterministic local planners

**References:** sections 34–36, 43–44, 57 Phases 6–7.

Generate reproducible reviewed plans for a small approved capability set before
adding a generative provider. Initial candidates are selected-silence removal,
reviewed-cut split suggestions, reviewed subtitle-boundary alignment, chapter
creation from reviewed markers and navigation summaries. Each rationale points
to current typed evidence, and no output applies automatically.

Required proof:

- same snapshot and brief produce the same plan;
- every operation has current preconditions and bounded impact;
- ambiguity returns alternatives or a question, not a guessed mutation;
- network absence has no effect;
- provider protocols remain unused in the first slice.

### AED-006 — Portable context and plan exchange

This deferred task follows sections 48–49 and 57 Phases 9–10. Only inspectable,
versioned typed data is allowed. Source media is excluded by default. Imported
plans are hostile input and pass the same validator/review path. A live socket,
shell, Swift, JavaScript, TSX, arbitrary filesystem or executable automation
surface is not authorized by this task.

## 107. Integration task cards

### INT-001 — Evidence grounding for generated plans

**References:** sections 68, 80–81, 91 Phases 7–8, 93.8–93.9.

**Prerequisites:** EVD-005 and AED-003.

**Outcome**

Each generated destructive operation declares the exact current evidence
revision(s) and support semantics needed to pass preflight. Evidence correction
invalidates affected draft plans but never mutates them or manual edits.

**Implementation checklist**

1. Add evidence snapshot digest and claim-revision pins to the existing plan
   schema; do not create another plan format.
2. Define operation-specific full-range, endpoint or human-review requirements.
3. Reject missing, stale, unresolved, corrected-out, weak or project-mismatched
   support.
4. Surface coverage and alternatives in the existing plan review UI.
5. Add proposal-only boundary audits after final exact-cut truth; heuristics can
   warn or propose, never outrank exact cut.

**Exit**

- every generated destructive edit has current sufficient support;
- correcting evidence marks only dependent plans stale;
- manual plans and manual editing remain usable under their explicit policy;
- boundary proposals never mutate without a fresh normal plan/review/commit.

### INT-002 — Truthful editorial handoff receipt

**References:** sections 83–84, 90.1–90.2, 91 Phase 9, 93.10.

Add a stable companion receipt to existing FCPXML/SRT export paths only after
INT-001 is complete and the owner approves its scope. The receipt binds actual
artifact bytes, project/source identity, current evidence/plan/commit identity
and exporter configuration. Generated date is metadata, not identity. Any byte
change fails validation. The receipt is not called a signature, and FCPXML/SRT
compatibility remains a separate receiving-tool result.

## 108. Voice Transformation task cards

### VTX-001 — Pure contracts and deterministic fake engine

**References:** sections 8–13, 16, 18–22 Phase 1, 21.1–21.4.

**Outcome**

Existing managed audio can enter an immutable provider-neutral request and a
deterministic fake prepared session can produce exact-length staged output with
failure/cancel seams. No real AI runtime or model exists.

**Proposed allowlist**

```text
ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/
  VoiceTransformation/
ios/Packages/TaptionSpeechPolicy/Tests/TaptionSpeechPolicyTests/
  VoiceTransformation*Tests.swift
ios/Taption/Core/Release/Speech/VoiceTransformation/
  VoiceTransformationEngine.swift
  VoiceTransformationPreparedSession.swift
  deterministic fake-engine test support
matching focused core tests
```

**Implementation checklist**

1. Capability-driven engine descriptor and parameters.
2. Immutable source/model/engine/parameter/speaker selection snapshot.
3. Stable request identity from canonical metadata and content hashes.
4. Exact frame/sample mapping and deterministic chunk/overlap ranges.
5. Selected-speaker policy defaulting to preserve original.
6. Fake prepared session with exact output, progress, delay, fail and cancel
   injection.
7. No Python, PyTorch, executable model, VoxWeave code or network path.

**Exit**

- exact sample/frame property tests pass across FPS/sample-rate matrices;
- identical request identity deduplicates, changed input does not;
- cancellation ends the fake session without publication;
- no project/UI/model download behavior exists.

### VTX-002 — Fake pipeline, lifecycle and project alternative

**References:** sections 12–16, 19–22 Phase 1, 21.3–21.5.

**Outcome**

The fake engine exercises the complete production-shaped decode, chunk,
assemble, validate, stage, atomic publish, persist, install, undo/redo and
reopen path.

**Proposed owners**

```text
ios/Taption/Core/Release/Speech/VoiceTransformation/
ios/Taption/Core/Common/Project/VoiceTransformation/
matching core/project/pipeline tests
```

**Implementation checklist**

- feature-owned job coordinator/store with durable states and retry links;
- one immutable execution snapshot and generation checks at every publish;
- full decode and duration/sample/hash/manifest validation;
- staging outside final destination and atomic publication;
- project-relative result manifest and bounded alternative retention;
- explicit Install action creating one project mutation and one undo;
- cancel, crash-recovery and interrupted-job cleanup;
- bounded preview cache with concurrent store/lookup/clear proof;
- resource scheduler seam, but no real inference resource.

**Exit**

- all failure injection leaves source/project unchanged;
- validated result survives reopen but never installs implicitly;
- source, subtitle text/timing and speaker-recognition profiles are byte/ID
  unchanged;
- cache/project assets have distinct deletion policy.

### VTX-003 — Localized fake-engine vertical slice

**References:** sections 7, 17, 20–22 Phase 2.

Add the feature-owned coordinator/presentation state, thin app bridge, input
selection, Original/A-B previews, capability controls, progress, cancellation,
retry, result and explicit installation using the fake engine. Use
`Language/screens/voice_transformation.json` and generated localization only.

Exit requires all states on compact iPhone and regular iPad, authored Korean,
VoiceOver/Dynamic Type/theme/keyboard coverage, zero-work closed state and a
runtime walkthrough. The UI must not imply that a real model or selectable
catalog is available.

### VTX-004 — Safe inert model lifecycle

**References:** sections 15, 18, 20, 22 Phase 3.

Implement catalog/manifest inspection, license/consent/device/storage admission
and download/install/verify/publish/revoke/delete states using only an approved
inert fixture. Use safe native data formats and hashes/signatures where the
product contract requires them. Test archive/path traversal, byte limits,
duplicate install, update, cancellation, clear/store/install races and
revocation. This task does not approve a real engine or weight.

### VTX-005 — Candidate engine gate

**References:** sections 3, 11, 16, 18, 22 Phase 4, 25.

This is a separate research/experimental branch only after explicit approval.
For one exact engine/model pair, record source commit, complete dependency
graph, licenses, redistribution/commercial/output/subject rights, model format,
archive impact and App Store constraints. Then run a tiny physical offline
prepare/one-chunk/cancel/exact-sample/memory/thermal feasibility test behind the
existing protocol.

Reject the candidate if it needs prohibited code/runtime, unsafe executable
weights, remote fallback, source overwrite, unbounded memory, or cannot
preserve exact output duration. Rejection leaves VTX-001–004 intact and does not
change app shipping behavior.

### VTX-006 — Offline real-engine MVP

Only an accepted VTX-005 candidate may enter this task. Complete short/full
transform, measured chunking/resampling/alignment/crossfade/loudness/cache,
device tiers, audio-quality review, storage, memory, thermal, interruption,
background, localization/accessibility and release gates from sections 16,
21–24. Selected-speaker, multi-lane export, record-then-transform and continuous
live audition remain separate later scopes.

## 109. Schema, persistence and migration freeze

Before a task writes project data, its PR must state all of the following:

| Question | Required answer |
|---|---|
| Canonical identity | Stable project/source/component/object IDs and digest inputs |
| Time domain | Integer half-open source/timeline frames and rational FPS |
| Schema version | Explicit integer version and supported range |
| Unknown version | Preserve or fail open for project truth; never reinterpret |
| Bounds | Maximum counts, strings, bytes, ranges, operations and nesting |
| Migration | Deterministic, tested and non-destructive |
| Atomicity | Staging, validation, publish and rollback owner |
| Staleness | Exact generations/revisions that invalidate the packet |
| Deletion | Project truth, managed asset and regenerable cache treated separately |
| Undo/save | Exactly where one mutation/undo/save boundary occurs |
| Privacy | Which content fields persist, export or remain derived only |

No migration may depend on a model/provider being available. Feature removal or
disablement must leave canonical project editing intact.

## 110. Validation matrix

Use the current `$taption-validate-change` procedure and serialize every Xcode
build through `ios/Scripts/build_lock.sh`. The table defines what must be
proved; the live skill owns the exact invocation.

| Change class | Minimum proof before review | Additional gate before completion |
|---|---|---|
| Documentation only | `git diff --check`, documentation validator | none |
| Pure package | parse/static checks, named package tests | hostile/property corpus where specified |
| Project codec/migration | focused codec tests, save/reopen, rollback | representative existing project fixtures |
| Coordinator/runtime | focused lifecycle/cancel/stale tests | simulator runtime state walkthrough |
| UI/localization | localization generation/check, UI/source/accessibility tests | iPad/iPhone layout and all-theme observation |
| Timeline/project mutation | exact-frame integration, undo/redo/save/reopen | physical interaction and playback observation |
| Cache/media | count/byte limits, store/lookup/clear races, cancellation | memory pressure, thermal and cache plateau on device |
| Voice engine/model | license/archive audit, fixture/core tests | named physical device audio/performance matrix |
| Export/receipt | artifact/codec/rollback tests | receiving-tool validation kept separate |
| Release candidate | focused + full required regression, locked Release build | version bump, install/readback and physical gates |

### 110.1 Required adversarial tests

Every new decoder/importer/project asset must cover:

- empty/truncated/malformed/oversized input;
- duplicate IDs and ambiguous keys;
- integer overflow and invalid frame/FPS values;
- unknown/future version;
- path traversal, symlink and archive expansion where files are accepted;
- cancellation at every await/publication boundary;
- stale generation arriving after a current result;
- concurrent store/lookup/clear or save/open where applicable;
- partial write and destination replacement;
- content-free diagnostics on failure.

### 110.2 Performance evidence

Measure main-actor occupied time separately from total elapsed time. At minimum
record:

- package validation by operation/claim count;
- snapshot/fingerprint by project size;
- transcript-health by word/range count;
- capture decode count and selected frame count;
- index size/update/query time;
- preview and commit peak memory/publication count;
- voice prepare/chunk/assemble/validate time and peak memory;
- cache hit, bytes, entries and plateau;
- active timeline drag/scrub responsiveness while background work runs.

No file I/O, hashing, decoding, model work, whole-project scan or lock wait may
run in a gesture callback or on a lock needed by the 240 Hz input lane.

### 110.3 Physical-only gates

The following cannot be declared PASS from static, simulator or install-only
evidence:

- 240 Hz touch/trackpad coexistence;
- exact visible frame identity around capture/cut boundaries;
- memory pressure, thermal behavior, battery and cache plateau;
- voice latency, output quality, artifacts, loudness and selected-range seams;
- audible boundary quality;
- background/route/interruption behavior;
- preview-to-commit visual/audio equivalence;
- long-project save/reopen/export behavior on the declared device tier.

## 111. Pull-request and branch map

Recommended PRs are intentionally smaller than the feature parts:

| PR label | Task IDs | Must not include |
|---|---|---|
| Evidence policy | EVD-001 | app, project, UI, provider |
| Transcript health | EVD-002 | STT rerun, model/runtime edits |
| Evidence asset | EVD-003 | pixels, search index, plan mutation |
| Evidence coordinator | EVD-004 | frame cache, project mutation |
| Evidence verification UI | EVD-005 | remote provider, cross-project search |
| Agent plan policy | AED-001 | app/project mutation/provider |
| Agent snapshot | AED-002 | preview/UI/provider |
| Agent transaction | AED-003 | evidence extraction/provider UI |
| Agent review UI | AED-004 | new media/model runtime |
| Local planners | AED-005 | network or auto-apply |
| Grounding | INT-001 | new claim/model types outside approval |
| Handoff receipt | INT-002 | new export format |
| Voice policy/fake | VTX-001 | project/UI/real runtime |
| Voice fake pipeline | VTX-002 | real model/provider |
| Voice fake UI | VTX-003 | real-model claims |
| Voice model lifecycle | VTX-004 | production weights/engine |
| Voice feasibility | VTX-005 | shipping enablement |
| Voice MVP | VTX-006 | selected-speaker/live/multi-lane scope |

Every PR handoff states changed owners/paths, data/schema impact, preserved
behavior, named test counts, build/simulator/device lanes, open gates and the
rollback boundary. A reviewer may identify defects but must not silently add a
new task to the PR.

## 112. Risk register and rollback boundaries

| Risk | Prevention | Detection | Rollback |
|---|---|---|---|
| Duplicate project truth | immutable derived packets only | save/reopen/fingerprint tests | remove adapter/asset projection |
| Stale async publication | generation/revision binding | stage-change tests and diagnostics | disable feature coordinator |
| Partial plan application | atomic transaction | failure injection after every operation | whole transaction rollback |
| Evidence false certainty | typed support/terminal rules | claim-kind matrix and UI warnings | revert claim revision |
| Transcript replacement loss | diagnosis only first | count/ID/text preservation tests | no mutation exists |
| Cache growth | byte/count caps and aggregate policy | race/plateau metrics | clear regenerable cache only |
| Main-thread stall | short locks and detached I/O | heartbeat/main-actor spans | disable background stage |
| Project corruption | version/bounds/atomic write | corrupt/future/partial fixtures | open project without feature asset |
| Voice rights violation | per-engine/model provenance gate | archive/catalog audit | remove catalog/runtime artifact |
| Voice source overwrite | alternative-only contract | hash/ID preservation tests | remove generated alternative |
| Remote data exposure | no network default, scoped consent later | network-disabled and payload tests | remove provider adapter/token |
| UI scope expansion | feature-owned panel and localization | source contract/path audit | remove bounded feature entry |
| Export overclaim | receipt and compatibility separated | receiving-tool matrix | withdraw receipt/claim, keep artifact |

## 113. Definition of ready

A task is **READY** only when:

- its prerequisite exists in current source;
- owner and exact paths are registered in current `CODEMAP.md`;
- required product/persistence/privacy/license decisions are resolved or the
  conservative default truly avoids them;
- the task has one topic branch/worktree/PR boundary;
- the exact edit allowlist and focused tests are stated before editing;
- unrelated dirty work is identified and preserved;
- required fixtures can be created without unapproved user data, model or
  dependency;
- physical-only gates are named before implementation.

If any item is false, the task is not “in progress”; it is blocked at its
specific missing decision or owner.

## 114. Definition of done

A task is **DONE** only when:

1. every requested behavior and non-goal in its task card is satisfied;
2. changed paths exactly match the approved allowlist;
3. canonical frame/project/source meaning is preserved;
4. schema, bounds, migration, cancellation, stale and rollback behavior are
   implemented and tested where applicable;
5. ContentViewModel and UI remain composition/presentation only;
6. disabled state performs no hidden work;
7. named tests pass with exact counts and generated evidence is stored only in
   approved report/handoff locations;
8. build, simulator, install, readback and physical observation are reported as
   separate facts;
9. device-only gaps remain explicitly open rather than inferred;
10. app source installation uses the release/version skill and matching active
    release note;
11. commit/push/merge/install/upload occur only under explicit owner authority;
12. rollback can remove/disable the bounded feature without reconstructing
    canonical project truth.

## 115. Resume protocol for a future implementation session

Use this sequence when the owner later says to execute the plan:

1. Read current `AGENTS.md`.
2. Read this Part IV and the detailed sections referenced by the selected task.
3. Run the live bootstrap in section 99.2.
4. Read every matching repository skill completely.
5. Confirm the selected task's prerequisites in current source.
6. Check whether `ACTION_ITEMS.md` maps a repository feature ID to the task.
7. Read only the closest `CODEMAP` owners and focused tests.
8. State one exact edit allowlist before the first edit.
9. Create the authorized isolated branch/worktree and Draft PR for source work.
10. Write the smallest failing proof, then the smallest complete change.
11. Validate in the lanes from section 110.
12. Compare final changed paths to the allowlist.
13. Report completed evidence, open physical/owner gates and rollback boundary.
14. Update durable unfinished outcomes in `ACTION_ITEMS.md`; do not append a
    dated implementation diary to this document.

### 115.1 Selection rule

Choose the first task in section 103 whose prerequisite exists and whose state
is READY or PLANNED, unless the owner's current request names a later task. Do
not skip a prerequisite because the later UI or provider work is more visible.

If current source already contains part of a task, audit it against the task's
exit criteria, implement only the missing bounded behavior, and preserve
verified code. Do not recreate a package, coordinator or cache under a second
name.

### 115.2 Handoff template

```text
Task ID:
Owner request:
Branch/worktree/PR:
Base and candidate SHA:
Approved allowlist:
Changed paths mapped to requested item:
Schema/project impact:
Behavior implemented:
Named tests and exact counts:
Build/simulator evidence:
Install/readback evidence:
Physical observation/log/screen-recording evidence:
Open gates:
Rollback boundary:
Worktree/remote state:
```

## 116. First executable source slice

After FND-001 is approved and complete, the default source action is exactly
`EVD-001`. It should create only the shared package manifest, evidence/shared
value types, canonical codec/digest policy and pure tests described in section
105. It must not include:

- app UI or localization;
- project persistence;
- media decode or frame capture;
- transcript-health thresholds;
- edit-plan operations;
- provider protocols;
- network, model or dependency work;
- changes to current STT, VAD, cut, speaker, timeline or export owners.

The first review question is not “Does the feature look complete?” It is:

> Can exact current Taption evidence be represented, bounded, encoded,
> digested, transitioned and rejected deterministically without importing the
> app or creating a second source of truth?

Only a proven yes unlocks EVD-002 and AED-001.

## 117. Final program rule

Build the program in this order:

```text
exact current truth
  -> bounded immutable evidence
  -> deterministic health and support policy
  -> managed, recoverable evidence history
  -> explicit human verification
  -> hostile-input-safe typed edit plan
  -> deterministic preview
  -> one reviewed atomic transaction
  -> truthful artifact receipt
```

Voice Transformation follows a parallel but separate rule:

```text
immutable source alternative request
  -> fake engine
  -> exact media pipeline
  -> validated atomic project alternative
  -> safe inert model lifecycle
  -> separately audited physical engine candidate
  -> offline MVP only after acceptance
```

Reject any shortcut that starts with a chat box, provider, downloadable model,
automatic mutation, live bridge or public release before the deterministic
owners, schemas, rollback paths and evidence gates exist.

## 118. ShortGPT clean-room audit and bounded applicability

> Research-only source: `RayVentura/ShortGPT`, audited at
> `3df4e0f7a422bf7386565d498bf4521a2544c614` on 2026-08-13.
> This section records product patterns, not implementation permission.
> No ShortGPT source, prompt, Python runtime, Docker image, FFmpeg build,
> MoviePy, Gradio, TinyDB, yt-dlp, Torch, Whisper, Edge TTS, external asset
> scraper, provider credential flow, or generated asset URL is copied, linked,
> bundled, translated, or made a Taption runtime dependency.

### 118.1 Audit disposition

ShortGPT's useful product pattern is a reviewable sequence:

```text
brief -> draft -> user correction -> explicit approval
  -> bounded candidate generation -> user asset choice
  -> validated edit plan -> preview -> explicit apply
```

Taption already owns the safe end of that sequence through the planned
immutable snapshot, evidence, typed edit plan, preview, transaction and receipt
contracts in sections 38–40, 79–82 and AED-001 through AED-006. ShortGPT's
mutable step counter, floating-point timestamps, best-effort JSON extraction,
automatic web asset retrieval, direct output publication, and post-hoc API
wrapping are rejected.

### 118.2 SCG-001 — Brief revision invalidates a draft plan

**Priority:** P1 enhancement to AED-004; no new product surface before FND-001.

A user may generate and correct an editorial brief repeatedly, but every
revision changes the canonical brief digest. A plan, preview, provider result or
candidate set bound to an older digest becomes `stale` and cannot apply.

**Owner:** planned `AgenticEditingCoordinator` and
`TaptionAgentEditingPolicy`; `ContentViewModel` remains presentation/composition
only.

**Risk:** a chat-like UI can imply that a changed instruction altered the
project. Provider text may also be mistaken for a committed edit.

**Required proof:**

- equal snapshot plus equal normalized brief yields the same local request ID;
- changing any result-affecting brief field invalidates earlier draft,
  candidates and preview;
- Apply is unavailable until an explicit review accepts a current plan;
- cancel, provider failure, save/reopen and stale callbacks produce zero
  project mutation;
- raw brief/provider text is excluded from diagnostics by default.

### 118.3 SCG-002 — Frame-bound visual candidate briefs

**Priority:** P2; planning only until a new Feature Boundaries entry is approved.

For a selected, evidence-backed source range, produce at most three semantic
visual-candidate phrases per exact half-open frame range. A candidate is not an
asset URL, download, import, clip, overlay or edit operation. It is a
reviewable hint that a user may use to search the existing licensed asset
library or explicitly import a separately licensed asset.

```swift
struct VisualCandidateBrief: Codable, Equatable, Sendable {
    let candidateID: UUID
    let sourceRange: AgentSourceFrameRange
    let phrases: [String]       // 1...3 normalized, bounded phrases
    let rationaleEvidenceIDs: [String]
    let safetyFlags: [VisualCandidateSafetyFlag]
    let inputBindingDigest: String
}
```

**State/coordinator/runtime/persistence owners:** must be registered first in
`FEATURE_BOUNDARIES.md`; bridges may only use the canonical media evidence,
managed project asset store, NLE document transaction and export owners.

**Risk:** remote planning can disclose transcript/context; externally sourced
media may lack commercial, attribution, geographic or redistribution rights;
automatic insertion could damage exact timeline truth.

**Required proof:**

- hostile/oversized provider output, non-frame-aligned ranges, duplicate IDs,
  more than three phrases, missing evidence and stale bindings fail closed;
- candidate generation changes neither project nor asset library;
- explicit later import records source/license metadata and remains undoable;
- selected asset placement uses existing exact frame/NLE transaction semantics;
- save/reopen/export retain only the approved managed asset, never a provider
  URL or credential.

### 118.4 SCG-003 — Provider consent and bounded usage receipt

**Priority:** P2; applies only if a separately approved remote planner exists.

Before one remote planning request, show the selected provider/model, exact
data classes leaving device, upper request budget and an optional cost estimate.
Persist only a redacted usage receipt after completion; never persist secrets,
raw prompts, transcript text, provider responses or media bytes in diagnostics.

**Owner:** planned provider adapter plus `AgenticEditingCoordinator`; no global
API-key singleton or app-wide monkey-patching.

**Risk:** privacy leakage, uncontrolled spend and ambiguous provider billing.

**Required proof:**

- no provider call without the per-request consent packet;
- mocked usage is bounded, attributed to the request digest and redacted;
- absent/malformed usage cannot silently become a zero-cost claim;
- offline/local planning behaves identically without a provider account;
- cancellation/failure records outcome code only and causes no project mutation.

### 118.5 SCG-004 — Verified stage checkpoints, not a last-step counter

**Priority:** P2 reinforcement for EVD/AED coordinators.

An expensive evidence, planning, preview or artifact stage may resume only when
its versioned input digest, output digest, schema version and validation result
all match. An interrupted or partially written stage is discarded or rebuilt;
it never advances merely because a numeric stage marker was saved.

**Owner:** existing planned `MediaEvidencePipeline`,
`AgenticEditingCoordinator` and feature-owned cache/persistence owners.

**Required proof:**

- failure injection before and after every staging/publication boundary leaves
  no visible project mutation;
- a source, evidence, brief or policy-version change invalidates dependent
  checkpoints;
- valid identical checkpoints are reusable and report their cache provenance;
- cancellation removes only current-run staging and preserves prior verified
  artifacts.

### 118.6 Explicit exclusions

Do not adopt automatic YouTube ingestion/publication, arbitrary web scraping,
automatic background-media replacement, automatic time-stretching, float-second
timeline truth, a parallel TinyDB project document, global API-key storage,
provider-account usage tracking by monkey patching, or an unreviewed generated
JSON editing schema. All edits remain exact-frame, typed, previewed, explicitly
accepted and atomically committed through current Taption owners.

### 118.7 Primary references

- https://github.com/RayVentura/ShortGPT/tree/3df4e0f7a422bf7386565d498bf4521a2544c614
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/LICENSE
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/shortGPT/engine/content_video_engine.py
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/shortGPT/engine/abstract_content_engine.py
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/shortGPT/editing_framework/editing_engine.py
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/shortGPT/gpt/gpt_editing.py
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/shortGPT/prompt_templates/editing_generate_videos.yaml
- https://github.com/RayVentura/ShortGPT/blob/3df4e0f7a422bf7386565d498bf4521a2544c614/requirements.txt
