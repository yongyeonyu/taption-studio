import Foundation

/// Which engine a 화자 인식 run should use.
///
/// Owner decision 2026-08-05: the acoustic window clusterer is no longer the
/// only possible route. The 화자 인식 tab gets an STT-style model picker, so the
/// engine has to be a first-class, persisted, routable value instead of a
/// string baked into one log line.
nonisolated enum SpeakerDiarizationEngineID: String, CaseIterable, Codable, Sendable {
    /// First-party acoustic 1.5 s window clustering. Ships inside the app, needs
    /// no download and no attribution.
    case acousticWindowClusterV2 = "on_device_acoustic_window_cluster_v2"
    /// FluidAudio's CoreML pyannote community-1 pipeline (powerset segmentation
    /// + WeSpeaker embeddings + VBx clustering) running on the Neural Engine.
    case fluidAudioPyannoteCommunity1 = "fluidaudio_pyannote_community_1"

    static let fallback = SpeakerDiarizationEngineID.acousticWindowClusterV2

    static func normalized(_ rawValue: String?) -> SpeakerDiarizationEngineID? {
        guard let rawValue else { return nil }
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Self(rawValue: trimmed)
    }
}

/// Everything the picker, the download lifecycle and the license gate need about
/// one engine, in one value.
///
/// `codeLicense` / `modelLicense` / `artifactSourceURL` are not decoration: this
/// is a paid closed-source App Store product, so an engine whose weights carry a
/// research-only or copyleft term must be visibly rejectable from source.
nonisolated struct SpeakerDiarizationEngineDescriptor: Equatable, Sendable {
    let id: SpeakerDiarizationEngineID
    /// English source string; the picker localizes it through `AppUIStrings`.
    let displayName: String
    let requiresModelDownload: Bool
    /// Total installed bytes of the artifact set. 0 for a bundled engine.
    let expectedByteCount: Int
    let checksumAlgorithm: String?
    /// SHA-256 of the artifact set. `nil` means the artifacts have NOT been
    /// pinned yet, which by policy makes the engine unusable.
    let checksum: String?
    let artifactSourceURL: String
    let upstreamModelURL: String
    let codeLicense: String
    let modelLicense: String
    /// CC-BY style terms oblige an in-app notice in the same release that ships
    /// the engine.
    let requiresAttributionNotice: Bool
    /// Exact SDK pin. Empty for a first-party engine.
    let packageVersion: String
    let packageRevision: String
    /// False until the app actually links and calls the engine's runtime. A
    /// descriptor is a plan, not an execution: `$taption-speech-ai` forbids
    /// inferring a runtime from a label, a toggle or a green build. Flipping
    /// this without a real call site is the one lie this type must never tell.
    let isRuntimeBound: Bool

    /// A downloadable engine may only be offered once its artifacts are pinned
    /// by digest AND size, exactly like `WhisperRecognitionModelDescriptor` —
    /// and the pin list itself has to still hash to the recorded manifest
    /// digest, so editing one entry in source cannot quietly widen what the app
    /// will accept.
    var hasPinnedArtifactManifest: Bool {
        guard requiresModelDownload else { return true }
        guard checksumAlgorithm == SpeakerDiarizationEngineArtifactManifest.algorithm,
              let checksum,
              checksum.count == 64,
              checksum.allSatisfy({ "0123456789abcdef".contains($0) }),
              expectedByteCount > 0,
              let manifest = SpeakerDiarizationEngineArtifacts.manifest(for: id),
              manifest.manifestDigest == checksum,
              manifest.totalByteCount == expectedByteCount,
              manifest.entriesAreWellFormed,
              manifest.manifestDigestIsIntact else {
            return false
        }
        return true
    }
}

nonisolated enum SpeakerDiarizationEngineCatalog {
    static let checksumAlgorithm = SpeakerDiarizationEngineArtifactManifest.algorithm

    /// Candidate research is recorded in
    /// `.agents/skills/taption-speech-ai/references/speaker-diarization-backend-alternatives.json`.
    /// Rejected there and deliberately absent here: any engine whose weights are
    /// research-only or copyleft.
    static let descriptors: [SpeakerDiarizationEngineDescriptor] = [
        SpeakerDiarizationEngineDescriptor(
            id: .acousticWindowClusterV2,
            displayName: AppUIStrings.speakerEngineAcousticName,
            requiresModelDownload: false,
            expectedByteCount: 0,
            checksumAlgorithm: nil,
            checksum: nil,
            artifactSourceURL: "first_party",
            upstreamModelURL: "first_party",
            codeLicense: "proprietary_first_party",
            modelLicense: "proprietary_first_party",
            requiresAttributionNotice: false,
            packageVersion: "",
            packageRevision: "",
            isRuntimeBound: true
        ),
        SpeakerDiarizationEngineDescriptor(
            id: .fluidAudioPyannoteCommunity1,
            displayName: AppUIStrings.speakerEngineFluidAudioName,
            requiresModelDownload: true,
            // Owner accepted the CC-BY-4.0 attribution duty on 2026-08-05, so
            // the artifact set is pinned by revision, per-file size and per-file
            // sha256. See `SpeakerDiarizationEngineArtifacts`.
            expectedByteCount: 21_599_417,
            checksumAlgorithm: SpeakerDiarizationEngineArtifactManifest.algorithm,
            checksum: "587cc8183ba909f57b2c86f4349ef3f990210c255aa5e6f9ab37ae0eb83362fd",
            artifactSourceURL: "https://huggingface.co/FluidInference/speaker-diarization-coreml",
            upstreamModelURL: "https://huggingface.co/pyannote/speaker-diarization-community-1",
            codeLicense: "Apache-2.0",
            modelLicense: "CC-BY-4.0",
            requiresAttributionNotice: true,
            packageVersion: "0.18.6",
            packageRevision: "c95fd7a2b744a70d6c58631093d5b6f8eabc81cd",
            // Linked and called: see `FluidAudioSpeakerDiarizer` and the
            // routing in `ContentViewModel+SpeakerDiarization`.
            isRuntimeBound: true
        )
    ]

    static func descriptor(for id: SpeakerDiarizationEngineID) -> SpeakerDiarizationEngineDescriptor? {
        descriptors.first { $0.id == id }
    }

    /// Engines the picker may show at all. An engine with an unverifiable
    /// artifact manifest is not offered — a user cannot consent to a download
    /// the app cannot verify.
    static var selectableDescriptors: [SpeakerDiarizationEngineDescriptor] {
        descriptors.filter { $0.hasPinnedArtifactManifest }
    }
}

/// Why a run may or may not start on the engine the owner picked.
nonisolated enum SpeakerDiarizationEngineReadiness: Equatable, Sendable {
    /// Installed and executable now.
    case ready
    /// Verified artifacts exist to fetch; the owner has to download them first.
    case needsDownload
    /// Offered but not usable yet, with a stable reason for logs and copy.
    case unavailable(reason: String)

    var canStart: Bool { self == .ready }
}

nonisolated enum SpeakerDiarizationEngineReadinessReason {
    static let unknownEngine = "unknown_engine"
    static let artifactsNotPinned = "artifacts_not_pinned"
    static let runtimeNotBound = "runtime_not_bound"
    static let downloadIncomplete = "download_incomplete"
}

/// The single decision point for "may this engine run right now".
///
/// Keeping it pure means the picker, the start button and the automation log all
/// read the same verdict instead of three drifting guesses.
nonisolated enum SpeakerDiarizationEngineStartPolicy {
    static func readiness(
        for id: SpeakerDiarizationEngineID,
        installState: WhisperRecognitionModelInstallState
    ) -> SpeakerDiarizationEngineReadiness {
        guard let descriptor = SpeakerDiarizationEngineCatalog.descriptor(for: id) else {
            return .unavailable(reason: SpeakerDiarizationEngineReadinessReason.unknownEngine)
        }
        return readiness(for: descriptor, installState: installState)
    }

    /// Descriptor-injecting form. It exists so the download-state half of the
    /// rule can be pinned by tests *before* any engine is runtime-bound —
    /// otherwise `runtimeNotBound` would mask it and the gating would ship
    /// unverified.
    static func readiness(
        for descriptor: SpeakerDiarizationEngineDescriptor,
        installState: WhisperRecognitionModelInstallState
    ) -> SpeakerDiarizationEngineReadiness {
        guard descriptor.hasPinnedArtifactManifest else {
            return .unavailable(
                reason: SpeakerDiarizationEngineReadinessReason.artifactsNotPinned
            )
        }
        guard descriptor.isRuntimeBound else {
            return .unavailable(reason: SpeakerDiarizationEngineReadinessReason.runtimeNotBound)
        }
        guard descriptor.requiresModelDownload else { return .ready }
        switch installState {
        case .installed:
            return .ready
        case .missing:
            return .needsDownload
        case .downloading, .deleting, .failed:
            return .unavailable(
                reason: SpeakerDiarizationEngineReadinessReason.downloadIncomplete
            )
        }
    }

    /// The engine a run actually uses. A stored selection that cannot run right
    /// now silently falls back to the bundled engine rather than failing the
    /// run: the owner asked for speakers, not for a model error.
    static func effectiveEngine(
        requested: SpeakerDiarizationEngineID,
        installState: WhisperRecognitionModelInstallState
    ) -> SpeakerDiarizationEngineID {
        readiness(for: requested, installState: installState).canStart
            ? requested
            : .fallback
    }

    /// Free-space preflight, same shape and headroom as the Whisper menu's:
    /// artifact bytes plus headroom, and an unknown sample means "proceed".
    static let downloadFreeSpaceHeadroomBytes: Int64 = 256 * 1024 * 1024

    static func downloadSpaceShortfallBytes(
        for id: SpeakerDiarizationEngineID,
        availableByteCount: Int64?
    ) -> Int64? {
        guard let descriptor = SpeakerDiarizationEngineCatalog.descriptor(for: id),
              descriptor.requiresModelDownload,
              descriptor.expectedByteCount > 0,
              let availableByteCount else {
            return nil
        }
        let required = Int64(descriptor.expectedByteCount) + downloadFreeSpaceHeadroomBytes
        guard availableByteCount < required else { return nil }
        return required - availableByteCount
    }
}

/// UserDefaults persistence for the picked engine.
///
/// Deliberately its own store rather than a new field on `EditorInterfaceSettings`,
/// whose Codable surface is large and fragile — the same reasoning as
/// `AutoCaptionSettingsStore`.
nonisolated enum SpeakerDiarizationEngineSelectionStore {
    private static let selectedEngineKey = "taption.speakerDiarization.selectedEngine"

    static func loadSelectedEngine(
        defaults: UserDefaults = .standard
    ) -> SpeakerDiarizationEngineID {
        SpeakerDiarizationEngineID.normalized(defaults.string(forKey: selectedEngineKey))
            ?? .fallback
    }

    static func saveSelectedEngine(
        _ engine: SpeakerDiarizationEngineID,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(engine.rawValue, forKey: selectedEngineKey)
    }
}
