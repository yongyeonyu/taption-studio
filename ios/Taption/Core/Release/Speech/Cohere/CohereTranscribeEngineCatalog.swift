import Foundation

// CTR1208A03 (owner 2026-12-08): Cohere Transcribe as a beta engine the user
// can choose. WhisperKit stays the default. The models are never bundled: the
// app downloads a revision-pinned, per-file-digest-pinned artifact set after
// the user asks for it, and only a verified directory is handed to the SDK.
//
// Facts below were read on 2026-12-08 from the Hugging Face repository
// metadata (license, revision, file sizes, LFS digests) and from FluidAudio
// v0.18.6 `Documentation/ASR/Cohere.md`. The memory figures are that
// document's Mac command-line measurements, not iPad measurements.

/// One downloadable Cohere Transcribe checkpoint.
nonisolated enum CohereTranscribeModelID: String, CaseIterable, Codable, Sendable {
    /// 2.0 Nano: INT8 encoder + FP16 decoder.
    case transcribe2Nano = "cohere_transcribe_2_nano_q8"
    /// 2.0: FP16 encoder + FP16 decoder. Memory-gated.
    case transcribe2 = "cohere_transcribe_2_f16"

    static func normalized(_ rawValue: String?) -> CohereTranscribeModelID? {
        guard let rawValue else { return nil }
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return Self(rawValue: trimmed)
    }
}

/// Everything the picker, the download lifecycle, the device gate and the
/// license gate need about one checkpoint, in one value. Adding a checkpoint
/// is one descriptor and one manifest.
nonisolated struct CohereTranscribeModelDescriptor: Equatable, Sendable {
    let id: CohereTranscribeModelID
    /// English source string; the picker localizes it through `AppUIStrings`.
    let displayName: String
    /// Total bytes of the pinned artifact set.
    let expectedByteCount: Int
    let checksumAlgorithm: String
    /// Manifest digest. Must equal the manifest's own recomputed digest.
    let checksum: String
    let artifactSourceURL: String
    let upstreamModelURL: String
    let codeLicense: String
    let modelLicense: String
    /// Exact SDK pin the runtime binding was written against.
    let packageVersion: String
    let packageRevision: String
    let minimumOSMajorVersion: Int
    /// Smallest device memory on which the checkpoint may be chosen. 0 means
    /// no memory gate.
    let minimumPhysicalMemoryBytes: UInt64
    /// The device memory size, as sold, that the gate corresponds to.
    let minimumNominalMemoryGigabytes: Int
    /// Peak resident memory the SDK documents for a Mac command-line run.
    /// Recorded as the reason for the gate, not as an iPad measurement.
    let documentedPeakResidentBytes: UInt64
    /// The SDK marks its Cohere support Beta; so does the picker.
    let isBeta: Bool
    /// The CoreML export carries no alignment heads, so the engine returns
    /// text only. Timing comes from the app's speech sections.
    let providesWordTimestamps: Bool

    var hasPinnedArtifactManifest: Bool {
        guard checksumAlgorithm == SpeakerDiarizationEngineArtifactManifest.algorithm,
              checksum.count == 64,
              checksum.allSatisfy({ "0123456789abcdef".contains($0) }),
              expectedByteCount > 0,
              let manifest = CohereTranscribeArtifacts.manifest(for: id),
              manifest.manifestDigest == checksum,
              manifest.totalByteCount == expectedByteCount,
              manifest.entriesAreWellFormed,
              manifest.manifestDigestIsIntact else {
            return false
        }
        return true
    }
}

nonisolated enum CohereTranscribeEngineCatalog {
    static let packageVersion = "0.18.6"
    static let packageRevision = "c95fd7a2b744a70d6c58631093d5b6f8eabc81cd"

    /// The 2.0 checkpoint may be chosen on devices sold with 8 GB of memory
    /// or more, which covers every M1 or later iPad (owner, 2026-12-13,
    /// COH8GB1213; it was 12 GB before). The SDK documents 4.2 GB resident
    /// for it, so on an 8 GB device it runs close to the per-app limit; that
    /// is unmeasured on an iPad. Devices report a little less than their
    /// nominal size, so the check sits at 7 GiB: above every 6 GB device,
    /// below every 8 GB one.
    static let transcribe2MinimumPhysicalMemoryBytes: UInt64 = 7 * 1024 * 1024 * 1024
    /// The size the reason shown to the user names.
    static let transcribe2NominalMemoryGigabytes = 8

    static let descriptors: [CohereTranscribeModelDescriptor] = [
        CohereTranscribeModelDescriptor(
            id: .transcribe2Nano,
            displayName: AppUIStrings.cohereModelNanoName,
            expectedByteCount: 529_794_507,
            checksumAlgorithm: SpeakerDiarizationEngineArtifactManifest.algorithm,
            checksum: "14fdfe56c47166b833941f3f2bd5f6202010dfaba20e68e2c0762e0bf0ab36dc",
            artifactSourceURL: "https://huggingface.co/FluidInference/cohere-transcribe-2.0-nano-coreml",
            upstreamModelURL: "https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano",
            codeLicense: "Apache-2.0",
            modelLicense: "Apache-2.0",
            packageVersion: packageVersion,
            packageRevision: packageRevision,
            // The INT8 encoder needs iOS 18; the app's deployment target is 18.0.
            minimumOSMajorVersion: 18,
            minimumPhysicalMemoryBytes: 0,
            minimumNominalMemoryGigabytes: 0,
            documentedPeakResidentBytes: 80 * 1024 * 1024,
            isBeta: true,
            providesWordTimestamps: false
        ),
        CohereTranscribeModelDescriptor(
            id: .transcribe2,
            displayName: AppUIStrings.cohereModelFullName,
            expectedByteCount: 4_255_175_806,
            checksumAlgorithm: SpeakerDiarizationEngineArtifactManifest.algorithm,
            checksum: "4773b3819749efb336af7668d590bba142c0f076730bb89ce2710baf64bf830f",
            artifactSourceURL: "https://huggingface.co/FluidInference/cohere-transcribe-2.0-coreml",
            upstreamModelURL: "https://huggingface.co/CohereLabs/cohere-transcribe-2.0",
            codeLicense: "Apache-2.0",
            modelLicense: "Apache-2.0",
            packageVersion: packageVersion,
            packageRevision: packageRevision,
            minimumOSMajorVersion: 18,
            minimumPhysicalMemoryBytes: transcribe2MinimumPhysicalMemoryBytes,
            minimumNominalMemoryGigabytes: transcribe2NominalMemoryGigabytes,
            documentedPeakResidentBytes: 4_200 * 1024 * 1024,
            isBeta: true,
            providesWordTimestamps: false
        )
    ]

    static func descriptor(for id: CohereTranscribeModelID) -> CohereTranscribeModelDescriptor? {
        descriptors.first { $0.id == id }
    }
}

/// The pinned artifact sets. Nothing else may be downloaded for this engine.
///
/// Each set is exactly what `FluidAudio.ModelNames.CohereTranscribe.requiredModels`
/// names at v0.18.6 (compiled encoder, compiled v3 decoder, vocabulary), not
/// the whole repository, which also carries `.mlpackage` sources and other
/// precisions. Sizes and digests of the weight files are the host's LFS object
/// ids; the small text files were hashed directly.
nonisolated enum CohereTranscribeArtifacts {
    static let transcribe2Nano = SpeakerDiarizationEngineArtifactManifest(
        repository: "FluidInference/cohere-transcribe-2.0-nano-coreml",
        revision: "e662d2c9cf781c4a6303f023d99999e8acfcbe87",
        modelSubdirectory: "q8",
        entries: [
            .init("cohere_decoder_cache_external_v3.mlmodelc/analytics/coremldata.bin", 243, "59e1059c7766ca10b1bb9117628781d57bbce5109e99dd43a8bef008ddcc62ad"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/coremldata.bin", 1127, "4aee9019bf9be03b38543480feb7a76e01a415762bd96474f8f2f591705dd277"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/metadata.json", 8727, "2b0cea92a591f7870656c67c443da500fd7fcaae1cdb9988f09d077533e8cf45"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/model.mil", 198499, "664cb97f69c9385d15f3fec2d14dea3fb67bd0d69fed42cbcc83d88182a34d4f"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/weights/weight.bin", 167981120, "466109cd7329c4c821a9dcd6fe100280aa07a64c7f2882a40788243d6403417f"),
            .init("cohere_encoder.mlmodelc/analytics/coremldata.bin", 243, "c150fc09c261bf8463ba41155267c03c19dbf2be7312077f32c618e26aee574d"),
            .init("cohere_encoder.mlmodelc/coremldata.bin", 540, "576fc238202d7677759121887a2fc97c904a330cafc08d40dbf77b4d83608769"),
            .init("cohere_encoder.mlmodelc/metadata.json", 2869, "f8514a5765b65fcb6851df62365d1d93b1f2399b587834039532d6e4bf3ee5de"),
            .init("cohere_encoder.mlmodelc/model.mil", 1301280, "2b6bcd7b39131ff3b87268781fdcaa14a8c13cef2fd6cb8b48500e23be20c5b8"),
            .init("cohere_encoder.mlmodelc/weights/weight.bin", 359977728, "6c7432dab450c7ada136c3b7efaceaac68cbddfba32c0cf664b07e79c8229475"),
            .init("vocab.json", 322131, "43439bf10b6818ed8df748a119abd0c8bd8d4d783baf5fa470d3a16903311076")
        ],
        manifestDigest: "14fdfe56c47166b833941f3f2bd5f6202010dfaba20e68e2c0762e0bf0ab36dc"
    )

    static let transcribe2 = SpeakerDiarizationEngineArtifactManifest(
        repository: "FluidInference/cohere-transcribe-2.0-coreml",
        revision: "3e9a4f2e3a86282173b26554533434beae79d29e",
        modelSubdirectory: "f16",
        entries: [
            .init("cohere_decoder_cache_external_v3.mlmodelc/analytics/coremldata.bin", 243, "ceee88110bdce7450ccb21e0f7286af986c5acb8f6e7721488776845c14e947f"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/coremldata.bin", 1623, "d9a0aa9779e24b34c2ea1b26b6dd64aad71794c0f5ae46ddc7e7f212e601555d"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/metadata.json", 13820, "b6129b912736a3bdfe623f6250a867bdf6f195b462bbcbdd73dcc5ca61738fc5"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/model.mil", 384935, "55ba0e3730db1446d0fe64ec5bebc6e747acb13643ef199c10b97399cd9b588e"),
            .init("cohere_decoder_cache_external_v3.mlmodelc/weights/weight.bin", 302232128, "d71006f19f7e9cd97f866df295583a691e7613a2de032f30d108628291e433b0"),
            .init("cohere_encoder.mlmodelc/analytics/coremldata.bin", 243, "36d7fd4ffdf65c7ce919526544c90c3f3676b511b2bc64fd28105de67568f1d2"),
            .init("cohere_encoder.mlmodelc/coremldata.bin", 540, "fa871747683994d31cb6458a4a0a3628a33cf24ce6d8dedc61475d2d63d2f1e3"),
            .init("cohere_encoder.mlmodelc/metadata.json", 2813, "f51096fb5eac61672ab66a69614ec5eef7f1b31ce706b42f40f61d44e1df08c9"),
            .init("cohere_encoder.mlmodelc/model.mil", 2321010, "2d40435845772c5c5295200276528a98d0e86517376208648fd9e43792c91953"),
            .init("cohere_encoder.mlmodelc/weights/weight.bin", 3949896320, "60d281eac35b82692881902d0bdb6cb2eeadd0ccd9d56268f69a350f764fac25"),
            .init("vocab.json", 322131, "43439bf10b6818ed8df748a119abd0c8bd8d4d783baf5fa470d3a16903311076")
        ],
        manifestDigest: "4773b3819749efb336af7668d590bba142c0f076730bb89ce2710baf64bf830f"
    )

    static func manifest(
        for id: CohereTranscribeModelID
    ) -> SpeakerDiarizationEngineArtifactManifest? {
        switch id {
        case .transcribe2Nano: return transcribe2Nano
        case .transcribe2: return transcribe2
        }
    }
}

/// Whether this device may choose a checkpoint at all, with the reason the
/// picker shows when it may not.
nonisolated enum CohereTranscribeDeviceAvailability: Equatable, Sendable {
    case available
    case requiresNewerOS(minimumMajorVersion: Int)
    case insufficientMemory(nominalGigabytes: Int)
    case artifactsNotPinned

    var isAvailable: Bool { self == .available }

    /// Stable, non-localized token for `logAutomation`.
    var logToken: String {
        switch self {
        case .available: return "available"
        case .requiresNewerOS: return "requires_newer_os"
        case .insufficientMemory: return "insufficient_memory"
        case .artifactsNotPinned: return "artifacts_not_pinned"
        }
    }
}

nonisolated enum CohereTranscribeDevicePolicy {
    static func availability(
        for descriptor: CohereTranscribeModelDescriptor,
        osMajorVersion: Int,
        physicalMemoryBytes: UInt64
    ) -> CohereTranscribeDeviceAvailability {
        guard descriptor.hasPinnedArtifactManifest else { return .artifactsNotPinned }
        guard osMajorVersion >= descriptor.minimumOSMajorVersion else {
            return .requiresNewerOS(minimumMajorVersion: descriptor.minimumOSMajorVersion)
        }
        guard physicalMemoryBytes >= descriptor.minimumPhysicalMemoryBytes else {
            return .insufficientMemory(nominalGigabytes: descriptor.minimumNominalMemoryGigabytes)
        }
        return .available
    }

    static func currentAvailability(
        for id: CohereTranscribeModelID,
        processInfo: ProcessInfo = .processInfo
    ) -> CohereTranscribeDeviceAvailability {
        guard let descriptor = CohereTranscribeEngineCatalog.descriptor(for: id) else {
            return .artifactsNotPinned
        }
        return availability(
            for: descriptor,
            osMajorVersion: processInfo.operatingSystemVersion.majorVersion,
            physicalMemoryBytes: processInfo.physicalMemory
        )
    }
}

/// Why a run may or may not start on the checkpoint the user picked.
nonisolated enum CohereTranscribeReadiness: Equatable, Sendable {
    case ready
    case needsDownload
    case unavailable(CohereTranscribeDeviceAvailability)
    case downloadIncomplete

    var canStart: Bool { self == .ready }
}

/// The single decision point for "may this checkpoint run right now".
nonisolated enum CohereTranscribeStartPolicy {
    static func readiness(
        for descriptor: CohereTranscribeModelDescriptor,
        availability: CohereTranscribeDeviceAvailability,
        installState: WhisperRecognitionModelInstallState
    ) -> CohereTranscribeReadiness {
        guard availability.isAvailable else { return .unavailable(availability) }
        switch installState {
        case .installed: return .ready
        case .missing: return .needsDownload
        case .downloading, .deleting, .failed: return .downloadIncomplete
        }
    }

    /// Same headroom as the speaker engine and the Whisper menu.
    static let downloadFreeSpaceHeadroomBytes: Int64 = 256 * 1024 * 1024

    /// Bytes missing for this checkpoint's own size plus headroom. `nil` when
    /// there is room, or when the free-space sample is unavailable.
    static func downloadSpaceShortfallBytes(
        for id: CohereTranscribeModelID,
        availableByteCount: Int64?
    ) -> Int64? {
        guard let descriptor = CohereTranscribeEngineCatalog.descriptor(for: id),
              descriptor.expectedByteCount > 0,
              let availableByteCount else {
            return nil
        }
        let required = Int64(descriptor.expectedByteCount) + downloadFreeSpaceHeadroomBytes
        guard availableByteCount < required else { return nil }
        return required - availableByteCount
    }
}

/// The user's engine choice. Off (nil) on a fresh install: WhisperKit stays
/// the default until a checkpoint is chosen here. Kept in app preferences on
/// this device, never in the project package.
nonisolated final class CohereTranscribeSelectionStore: @unchecked Sendable {
    static let selectedModelKey = "finalier.onDeviceSTT.cohere.selectedModel.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var selectedModelID: CohereTranscribeModelID? {
        get { CohereTranscribeModelID.normalized(defaults.string(forKey: Self.selectedModelKey)) }
        set {
            if let newValue {
                defaults.set(newValue.rawValue, forKey: Self.selectedModelKey)
            } else {
                defaults.removeObject(forKey: Self.selectedModelKey)
            }
        }
    }
}
