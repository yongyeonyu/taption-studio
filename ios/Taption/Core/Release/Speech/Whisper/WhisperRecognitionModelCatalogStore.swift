import Foundation
import TaptionSpeechRuntimeKit

nonisolated enum WhisperRecognitionModelID: String, CaseIterable, Codable, Hashable, Sendable {
    case appleSpeechTranscriber = "apple_speech_transcriber"
    case smallMultilingual = "small_multilingual"
    case mediumMultilingual = "medium_multilingual"
    case largeMultilingual = "large_multilingual"
    case largeV3TurboSTT2 = "large_v3_turbo_stt2"
    // STTUNI1213 (owner 2026-12-13): the Auto Caption list also carries the
    // optional on-device Cohere checkpoints and the cloud engines, so one pick
    // order names STT1/STT2 for every engine. These have no WhisperKit model
    // folder and no `WhisperRecognitionModelCatalog` descriptor; their list
    // entry, readiness and lane rules live in `SpeechRecognitionModelList.swift`.
    // The Cohere raw values equal `CohereTranscribeModelID`'s.
    case cohereTranscribe2Nano = "cohere_transcribe_2_nano_q8"
    case cohereTranscribe2 = "cohere_transcribe_2_f16"
    case deepgram = "deepgram"
    case elevenLabsScribe = "elevenlabs_scribe"
    case cartesiaInk = "cartesia_ink"
}

nonisolated enum WhisperRecognitionMenuPhase: String, Equatable, Sendable {
    case idle
    case downloading
    case installed
    case recognizing
    case deleting
    case cancelled
    case failed

    var isBusy: Bool {
        switch self {
        case .downloading, .recognizing, .deleting:
            return true
        case .idle, .installed, .cancelled, .failed:
            return false
        }
    }
}

nonisolated enum WhisperRecognitionEnsembleLane: String, Codable, CaseIterable, Sendable {
    case stt1 = "STT1"
    case stt2 = "STT2"
    case vad = "VAD"
}

nonisolated enum WhisperRecognitionEnsembleLaneStatus: String, Codable, Sendable {
    case off
    case on
    case queued
    case running
    case complete
    case failed
    case blocked

    /// `off`/`on` describe how the menu is *configured*; every other value
    /// reports what an actual pass did. The Auto Caption status window may
    /// re-derive a configuration value from the live selection, but it must
    /// never overwrite a runtime result.
    var isConfigurationValue: Bool {
        switch self {
        case .off, .on:
            return true
        case .queued, .running, .complete, .failed, .blocked:
            return false
        }
    }
}

nonisolated struct WhisperRecognitionEnsembleIndicator: Equatable, Codable, Sendable {
    let lane: WhisperRecognitionEnsembleLane
    let status: WhisperRecognitionEnsembleLaneStatus

    var compactLabel: String {
        "\(lane.rawValue) \(status.rawValue)"
    }
}

nonisolated struct WhisperRecognitionMenuState: Equatable, Sendable {
    /// Ordered Auto Caption model picks. Index 0 owns the STT1 lane and index 1
    /// owns the STT2 lane, so the slot a model occupies is decided purely by the
    /// order the user selected it in. Owner 2026-07-30: this MAY be empty —
    /// deselecting every model is a legal state and Auto Caption then refuses to
    /// start. Never longer than
    /// `SpeechRecognitionModelSlotOrderPolicy.slotCapacity`.
    private(set) var modelSelectionOrder: [WhisperRecognitionModelID]
    var installedModelIDs: Set<WhisperRecognitionModelID>
    var modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo]
    /// Model whose download/update is in flight. Any catalog model can be
    /// fetched now that the list is unified, so this is no longer implied by the
    /// STT1 pick. Always `nil` outside `.downloading`.
    private(set) var downloadingModelID: WhisperRecognitionModelID?
    var usesFullSTT2Comparison: Bool
    var phase: WhisperRecognitionMenuPhase
    var progressFraction: Double
    var detailText: String
    var ensembleIndicators: [WhisperRecognitionEnsembleIndicator]

    init(
        selectedModelID: WhisperRecognitionModelID = .smallMultilingual,
        stt2ModelID: WhisperRecognitionModelID? = nil,
        modelSelectionOrder: [WhisperRecognitionModelID]? = nil,
        installedModelIDs: Set<WhisperRecognitionModelID> = [],
        modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo] = [:],
        downloadingModelID: WhisperRecognitionModelID? = nil,
        usesSTT2Candidate: Bool = false,
        usesFullSTT2Comparison: Bool = false,
        phase: WhisperRecognitionMenuPhase = .idle,
        progressFraction: Double = 0,
        detailText: String = "Whisper ready",
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator] = WhisperRecognitionMenuState.defaultEnsembleIndicators
    ) {
        var requestedOrder: [WhisperRecognitionModelID]
        if let modelSelectionOrder {
            requestedOrder = modelSelectionOrder
        } else {
            requestedOrder = [selectedModelID]
            if let stt2ModelID {
                requestedOrder.append(stt2ModelID)
            } else if usesSTT2Candidate {
                requestedOrder.append(WhisperRecognitionSTT2Candidate.fixed.runtimeModelID)
            }
        }
        let resolvedOrder = SpeechRecognitionModelSlotOrderPolicy.normalized(requestedOrder)
        self.modelSelectionOrder = resolvedOrder
        self.installedModelIDs = installedModelIDs
        self.modelInstallInfosByID = modelInstallInfosByID
        self.downloadingModelID = phase == .downloading ? downloadingModelID : nil
        // Full comparison is an STT2 option; without an STT2 slot it can never
        // be armed, so clamp instead of letting the two flags disagree.
        self.usesFullSTT2Comparison = usesFullSTT2Comparison && resolvedOrder.count > 1
        self.phase = phase
        self.progressFraction = min(1, max(0, progressFraction))
        self.detailText = detailText
        self.ensembleIndicators = ensembleIndicators
    }

    /// The STT1 lane model — the first entry of `modelSelectionOrder`, or `nil`
    /// when the user has deselected everything. This is the recognition truth:
    /// anything that actually runs a pass must read this and refuse when it is
    /// `nil`.
    var stt1ModelID: WhisperRecognitionModelID? {
        modelSelectionOrder.first
    }

    /// Whether any model is selected at all.
    var hasSelectedModel: Bool {
        !modelSelectionOrder.isEmpty
    }

    /// The model the panel's file-management chrome (download/update/delete
    /// targeting, header status name) points at. It falls back to the launch
    /// default so those display paths stay total; it is NOT a statement that a
    /// model is selected. Use `stt1ModelID` for anything that starts a pass.
    var selectedModelID: WhisperRecognitionModelID {
        stt1ModelID ?? .smallMultilingual
    }

    /// The STT2 lane model — the second entry, or `nil` when fewer than two
    /// models were selected.
    var stt2ModelID: WhisperRecognitionModelID? {
        modelSelectionOrder.count > 1 ? modelSelectionOrder[1] : nil
    }

    var usesSTT2Candidate: Bool {
        stt2ModelID != nil
    }

    var modelSlotSelection: SpeechRecognitionModelSlotOrderPolicy.Selection {
        SpeechRecognitionModelSlotOrderPolicy.Selection(
            orderedModelIDs: modelSelectionOrder
        )
    }

    /// `nil` when the selected STT2 lane can actually execute. Non-`nil` means
    /// the assignment is legal but the runtime cannot drive that lane yet.
    var stt2LaneUnavailability: SpeechRecognitionEngineLaneCapability.STT2Unavailability? {
        SpeechRecognitionEngineLaneCapability.stt2Unavailability(
            stt1ModelID: stt1ModelID,
            stt2ModelID: stt2ModelID
        )
    }

    func slot(for modelID: WhisperRecognitionModelID) -> SpeechRecognitionModelSlot? {
        modelSlotSelection.slot(for: modelID)
    }

    var isRecognitionRunning: Bool {
        phase == .recognizing
    }

    var selectedModelInstallInfo: WhisperRecognitionModelInstallInfo? {
        modelInstallInfosByID[selectedModelID]
    }

    var isSTT2TurboInstalled: Bool {
        installedModelIDs.contains(.largeV3TurboSTT2)
    }

    /// Whether the model currently holding the STT2 slot is ready to run.
    var isSTT2SlotModelInstalled: Bool {
        guard let stt2ModelID else { return false }
        return installedModelIDs.contains(stt2ModelID)
    }

    static let defaultEnsembleIndicators: [WhisperRecognitionEnsembleIndicator] = [
        WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .off),
        WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .off),
        WhisperRecognitionEnsembleIndicator(lane: .vad, status: .on)
    ]

    /// STT1 is `on` as soon as a model owns the lane. Selection is the only
    /// source of that fact, so it is read from `modelSelectionOrder` and never
    /// from a previously stored indicator.
    var stt1ConfigurationStatus: WhisperRecognitionEnsembleLaneStatus {
        stt1ModelID == nil ? .off : .on
    }

    /// The second pick runs as a refinement pass, so its configured value keeps
    /// the established `queued` wording instead of `on`.
    var stt2ConfigurationStatus: WhisperRecognitionEnsembleLaneStatus {
        stt2ModelID == nil ? .off : .queued
    }

    /// Owner 2026-08-04 defect ("stt1 선택해도 off로 나옴"): the status window
    /// used to print the stored `ensembleIndicators` verbatim, and no write path
    /// ever moved STT1 off its launch `off` value outside a running pass — so a
    /// selected STT1 model still read `STT1 off`. A lane parked on a
    /// configuration value is now re-derived from the live selection; a runtime
    /// status written by an actual pass (queued/running/complete/failed/blocked)
    /// is preserved, and VAD keeps its own runtime meaning.
    var mirroredEnsembleIndicators: [WhisperRecognitionEnsembleIndicator] {
        ensembleIndicators.map { indicator in
            guard indicator.status.isConfigurationValue else { return indicator }
            switch indicator.lane {
            case .stt1:
                return WhisperRecognitionEnsembleIndicator(
                    lane: .stt1,
                    status: stt1ConfigurationStatus
                )
            case .stt2:
                return WhisperRecognitionEnsembleIndicator(
                    lane: .stt2,
                    status: stt2ConfigurationStatus
                )
            case .vad:
                return indicator
            }
        }
    }

    var compactEnsembleStatusText: String {
        mirroredEnsembleIndicators.map(\.compactLabel).joined(separator: " · ")
    }
}

/// Settings "모델 저장 공간" summary: how many recognition models are installed,
/// their combined on-disk bytes, and which of them are unused (installed but not
/// currently selected) so the owner can reclaim space explicitly.
nonisolated struct WhisperModelStorageSummary: Equatable, Sendable {
    let installedModelCount: Int
    let totalInstalledByteCount: Int
    let unusedModelIDs: [WhisperRecognitionModelID]
}

nonisolated struct WhisperRecognitionModelInstallInfo: Equatable, Codable, Sendable {
    let modelID: WhisperRecognitionModelID
    let runtimeVariant: String
    let modelRepository: String
    let installedVersion: String
    let availableVersion: String
    let checksum: String
    let checksumAlgorithm: String?
    let checksumSource: String?
    let installedByteCount: Int?
    let installedAtISO8601: String
    let localPathTail: String
    let localPathCategory: String?

    init(
        modelID: WhisperRecognitionModelID,
        runtimeVariant: String,
        modelRepository: String,
        installedVersion: String,
        availableVersion: String,
        checksum: String,
        checksumAlgorithm: String? = nil,
        checksumSource: String? = nil,
        installedByteCount: Int? = nil,
        installedAtISO8601: String,
        localPathTail: String,
        localPathCategory: String? = nil
    ) {
        self.modelID = modelID
        self.runtimeVariant = runtimeVariant
        self.modelRepository = modelRepository
        self.installedVersion = installedVersion
        self.availableVersion = availableVersion
        self.checksum = checksum
        self.checksumAlgorithm = checksumAlgorithm
        self.checksumSource = checksumSource
        self.installedByteCount = installedByteCount
        self.installedAtISO8601 = installedAtISO8601
        self.localPathTail = localPathTail
        self.localPathCategory = localPathCategory
    }

    var isUpdateAvailable: Bool {
        !installedVersion.isEmpty
            && !availableVersion.isEmpty
            && installedVersion != availableVersion
    }

    var installedSizeText: String? {
        guard let installedByteCount, installedByteCount > 0 else { return nil }
        return ByteCountFormatter.string(
            fromByteCount: Int64(installedByteCount),
            countStyle: .file
        )
    }
}

nonisolated enum WhisperRecognitionModelLocalPathCategory {
    static let documentsWhisperMenu = "documents_whisper_menu"
    static let applicationSupportWhisperMenu = "application_support_whisper_menu"
    static let huggingFaceDownloadCache = "huggingface_download_cache"
    static let appContainerOther = "app_container_other"

    static func category(for url: URL) -> String {
        let path = url.standardizedFileURL.path.lowercased()
        if path.contains("/.cache/huggingface/download/") {
            return huggingFaceDownloadCache
        }
        if path.contains("/documents/whispermodels/menu/") {
            return documentsWhisperMenu
        }
        if path.contains("/application support/whispermodels/menu/") {
            return applicationSupportWhisperMenu
        }
        return appContainerOther
    }
}

nonisolated struct WhisperRecognitionSTT2Candidate: Equatable, Codable, Sendable {
    let sourceModelID: String
    let sourceModelCardURL: String
    let sourceLicense: String
    let runtimeModelID: WhisperRecognitionModelID
    let runtimeVariant: String
    let modelRepository: String
    let licenseMetadataStatus: String
    let releaseGate: String

    static let fixed = WhisperRecognitionSTT2Candidate(
        sourceModelID: "openai/whisper-large-v3-turbo",
        sourceModelCardURL: "https://huggingface.co/openai/whisper-large-v3-turbo",
        sourceLicense: "mit",
        runtimeModelID: .largeV3TurboSTT2,
        runtimeVariant: "openai_whisper-large-v3-v20240930_turbo_632MB",
        modelRepository: "argmaxinc/whisperkit-coreml",
        licenseMetadataStatus: "source_license_mit_checked_2026-06-28_release_review_required",
        releaseGate: "internal_selective_only"
    )

    static func validation(for modelID: WhisperRecognitionModelID) -> Self? {
        if modelID == fixed.runtimeModelID {
            return fixed
        }
        guard let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID) else {
            return nil
        }
        return Self(
            sourceModelID: "",
            sourceModelCardURL: "",
            sourceLicense: "",
            runtimeModelID: modelID,
            runtimeVariant: descriptor.runtimeVariant,
            modelRepository: descriptor.modelRepository,
            licenseMetadataStatus: descriptor.gate == .systemManaged
                ? "system_managed"
                : "catalog_descriptor_only_release_review_required",
            releaseGate: descriptor.gate == .systemManaged
                ? "system_managed"
                : "proof_only_benchmark"
        )
    }
}

nonisolated enum WhisperRecognitionModelGate: String, Codable, Sendable {
    case systemManaged = "system_managed"
    case firstProof = "first_proof"
    case blockedUntilSmallProof = "blocked_until_small_proof"
    case blockedUntilManifestProof = "blocked_until_manifest_proof"

    init(runtimeGate: SpeechRuntimeModelGate) {
        switch runtimeGate {
        case .systemManaged:
            self = .systemManaged
        case .firstProof:
            self = .firstProof
        case .blockedUntilSmallProof:
            self = .blockedUntilSmallProof
        case .blockedUntilManifestProof:
            self = .blockedUntilManifestProof
        }
    }
}

nonisolated struct WhisperRecognitionModelDescriptor: Equatable, Codable, Sendable {
    let id: WhisperRecognitionModelID
    let displayName: String
    let family: String
    let runtimeVariant: String
    let modelRepository: String
    let isMultilingual: Bool
    let gate: WhisperRecognitionModelGate
    let requiresChecksum: Bool
    let checksum: String?
    let checksumAlgorithm: String?
    let expectedByteCount: Int?
    let isRuntimeDownloadSupported: Bool

    var isEnabledForFirstProof: Bool {
        gate == .firstProof
    }

    var availableVersion: String {
        runtimeVariant
    }

    var hasPinnedArtifactManifest: Bool {
        guard requiresChecksum,
              checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm,
              let checksum,
              WhisperRecognitionModelManifestEntry.isSHA256(checksum),
              let expectedByteCount,
              expectedByteCount > 0 else {
            return false
        }
        return true
    }

    func pinnedArtifactMatches(checksum actualChecksum: String, byteCount actualByteCount: Int) -> Bool {
        hasPinnedArtifactManifest
            && checksum == actualChecksum
            && expectedByteCount == actualByteCount
    }
}

nonisolated enum WhisperRecognitionModelCatalog {
    static let descriptors: [WhisperRecognitionModelDescriptor] =
        SpeechRuntimeModelCatalog.descriptors.compactMap { descriptor in
            guard let id = WhisperRecognitionModelID(rawValue: descriptor.id.rawValue) else {
                return nil
            }
            return WhisperRecognitionModelDescriptor(
                id: id,
                displayName: descriptor.displayName,
                family: descriptor.family,
                runtimeVariant: descriptor.runtimeVariant,
                modelRepository: descriptor.modelRepository,
                isMultilingual: descriptor.isMultilingual,
                gate: WhisperRecognitionModelGate(runtimeGate: descriptor.gate),
                requiresChecksum: descriptor.requiresChecksum,
                checksum: descriptor.checksum,
                checksumAlgorithm: descriptor.checksumAlgorithm,
                expectedByteCount: descriptor.expectedByteCount,
                isRuntimeDownloadSupported: descriptor.isRuntimeDownloadSupported
            )
        }

    static var primaryDescriptors: [WhisperRecognitionModelDescriptor] {
        descriptors.filter { $0.id != .largeV3TurboSTT2 }
    }

    /// Owner 2026-07-29: the Auto Caption panel shows ONE model list. STT1/STT2
    /// are slots decided by selection order, not separate model groups, so the
    /// Turbo model is listed alongside every other recognition model.
    static var unifiedDescriptors: [WhisperRecognitionModelDescriptor] {
        descriptors
    }

    static var firstProofModel: WhisperRecognitionModelDescriptor {
        descriptors.first { $0.gate == .firstProof }!
    }

    static func descriptor(for id: WhisperRecognitionModelID) -> WhisperRecognitionModelDescriptor? {
        descriptors.first { $0.id == id }
    }

    static func runtimeDownloadIsSupported(for id: WhisperRecognitionModelID) -> Bool {
        descriptor(for: id)?.isRuntimeDownloadSupported == true
    }
}

nonisolated struct WhisperRecognitionSmallPipelineProof: Equatable, Codable, Sendable {
    let modelID: WhisperRecognitionModelID
    let sameClipProofPath: String
    let baselineProofRunID: String
    let completed: Bool
    let checksumVerified: Bool
    let subtitleCount: Int
    let elapsedSeconds: TimeInterval

    var isAccepted: Bool {
        modelID == .smallMultilingual
            && completed
            && checksumVerified
            && !sameClipProofPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !baselineProofRunID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && subtitleCount > 0
            && elapsedSeconds > 0
    }
}

nonisolated struct WhisperRecognitionModelManifestEntry: Equatable, Codable, Sendable {
    let modelID: WhisperRecognitionModelID
    let runtimeVariant: String
    let modelRepository: String
    let checksumAlgorithm: String
    let expectedChecksum: String
    let expectedByteCount: Int
    let archiveFilename: String
    let downloadPath: String
    let downloadsExecutableCode: Bool

    var isStructurallyValid: Bool {
        runtimeVariant.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            && modelRepository.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            && checksumAlgorithm == WhisperRecognitionModelChecksum.algorithm
            && Self.isSHA256(expectedChecksum)
            && expectedByteCount > 0
            && archiveFilename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            && downloadPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            && !downloadsExecutableCode
    }

    static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { character in
            character.isNumber || ("a"..."f").contains(character.lowercased())
        }
    }
}

nonisolated struct WhisperRecognitionModelManifest: Equatable, Codable, Sendable {
    let schemaVersion: Int
    let issuer: String
    let manifestID: String
    let generatedAt: Date
    let entries: [WhisperRecognitionModelManifestEntry]

    var isTaptionControlled: Bool {
        schemaVersion >= 1
            // Wire identifier of the manifest issuer; it stays the Taption codename
            // (the public product name is user-visible copy only).
            && issuer == "Taption"
            && !manifestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func entry(for modelID: WhisperRecognitionModelID) -> WhisperRecognitionModelManifestEntry? {
        entries.first { $0.modelID == modelID }
    }
}

nonisolated struct WhisperRecognitionModelDownloadProof: Equatable, Codable, Sendable {
    let modelID: WhisperRecognitionModelID
    let manifestID: String
    let expectedChecksum: String
    let actualChecksum: String
    let expectedByteCount: Int
    let actualByteCount: Int
    let downloadedFromTaptionManifest: Bool
    let downloadRetryCount: Int
    let downloadDurationSeconds: TimeInterval
    let resolvedLocalPath: String

    var isAccepted: Bool {
        downloadedFromTaptionManifest
            && !manifestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && expectedChecksum == actualChecksum
            && WhisperRecognitionModelManifestEntry.isSHA256(actualChecksum)
            && expectedByteCount > 0
            && expectedByteCount == actualByteCount
            && downloadRetryCount >= 0
            && downloadDurationSeconds >= 0
            && !resolvedLocalPath.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

nonisolated struct WhisperRecognitionModelExpansionDecision: Equatable, Codable, Sendable {
    let modelID: WhisperRecognitionModelID
    let isExpansionEligible: Bool
    let isDownloadEnabled: Bool
    let reason: String
    let requiredProofFields: [String]
}

nonisolated enum WhisperRecognitionModelExpansionGate {
    static let mediumRequiredProofFields = [
        "manifest.schemaVersion",
        "manifest.issuer",
        "manifest.manifestID",
        "entry.modelID",
        "entry.downloadsExecutableCode",
        "entry.checksumAlgorithm",
        "entry.expectedChecksum",
        "entry.expectedByteCount",
        "downloadProof.actualChecksum",
        "downloadProof.actualByteCount",
        "downloadProof.downloadedFromTaptionManifest",
        "downloadProof.downloadRetryCount",
        "downloadProof.downloadDurationSeconds",
        "downloadProof.resolvedLocalPath"
    ]

    static let largeRequiredProofFields = [
        "smallProof.sameClipProofPath",
        "smallProof.baselineProofRunID",
        "smallProof.completed",
        "smallProof.checksumVerified",
        "smallProof.subtitleCount",
        "smallProof.elapsedSeconds"
    ]

    static func decision(
        for modelID: WhisperRecognitionModelID,
        manifest: WhisperRecognitionModelManifest? = nil,
        downloadProof: WhisperRecognitionModelDownloadProof? = nil,
        smallProof: WhisperRecognitionSmallPipelineProof? = nil
    ) -> WhisperRecognitionModelExpansionDecision {
        switch modelID {
        case .appleSpeechTranscriber:
            return WhisperRecognitionModelExpansionDecision(
                modelID: modelID,
                isExpansionEligible: true,
                isDownloadEnabled: false,
                reason: "apple_speechtranscriber_system_managed",
                requiredProofFields: []
            )
        case .smallMultilingual:
            return WhisperRecognitionModelExpansionDecision(
                modelID: modelID,
                isExpansionEligible: true,
                isDownloadEnabled: true,
                reason: "small_first_proof_model",
                requiredProofFields: []
            )
        case .mediumMultilingual:
            return mediumDecision(modelID: modelID, manifest: manifest, downloadProof: downloadProof)
        case .largeMultilingual, .largeV3TurboSTT2:
            return largeDecision(modelID: modelID, smallProof: smallProof)
        case .cohereTranscribe2Nano, .cohereTranscribe2, .deepgram, .elevenLabsScribe, .cartesiaInk:
            // STTUNI1213: not a WhisperKit model. Nothing is downloaded
            // through this gate; Cohere has its own pinned installer.
            return WhisperRecognitionModelExpansionDecision(
                modelID: modelID,
                isExpansionEligible: false,
                isDownloadEnabled: false,
                reason: "not_a_whisperkit_model",
                requiredProofFields: []
            )
        }
    }

    private static func mediumDecision(
        modelID: WhisperRecognitionModelID,
        manifest: WhisperRecognitionModelManifest?,
        downloadProof: WhisperRecognitionModelDownloadProof?
    ) -> WhisperRecognitionModelExpansionDecision {
        if manifest == nil,
           downloadProof == nil,
           let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID),
           descriptor.isRuntimeDownloadSupported,
           descriptor.hasPinnedArtifactManifest {
            return WhisperRecognitionModelExpansionDecision(
                modelID: modelID,
                isExpansionEligible: true,
                isDownloadEnabled: true,
                reason: "medium_catalog_manifest_pinned",
                requiredProofFields: []
            )
        }
        guard let manifest, manifest.isTaptionControlled else {
            return blocked(modelID: modelID, reason: "medium_manifest_missing", fields: mediumRequiredProofFields)
        }
        guard let entry = manifest.entry(for: modelID), entry.isStructurallyValid else {
            return blocked(modelID: modelID, reason: "medium_manifest_entry_invalid", fields: mediumRequiredProofFields)
        }
        guard let downloadProof,
              downloadProof.modelID == modelID,
              downloadProof.manifestID == manifest.manifestID,
              downloadProof.expectedChecksum == entry.expectedChecksum,
              downloadProof.expectedByteCount == entry.expectedByteCount,
              downloadProof.isAccepted else {
            return blocked(modelID: modelID, reason: "medium_download_proof_missing", fields: mediumRequiredProofFields)
        }
        return WhisperRecognitionModelExpansionDecision(
            modelID: modelID,
            isExpansionEligible: true,
            isDownloadEnabled: true,
            reason: "medium_manifest_checksum_download_proof_passed",
            requiredProofFields: []
        )
    }

    private static func largeDecision(
        modelID: WhisperRecognitionModelID,
        smallProof: WhisperRecognitionSmallPipelineProof?
    ) -> WhisperRecognitionModelExpansionDecision {
        guard smallProof?.isAccepted == true else {
            return blocked(modelID: modelID, reason: "large_requires_small_pipeline_proof", fields: largeRequiredProofFields)
        }
        return WhisperRecognitionModelExpansionDecision(
            modelID: modelID,
            isExpansionEligible: true,
            isDownloadEnabled: false,
            reason: "large_small_pipeline_proof_passed_runtime_download_deferred",
            requiredProofFields: ["large.runtimeDownloadProof", "large.memoryThermalBenchmark"]
        )
    }

    private static func blocked(
        modelID: WhisperRecognitionModelID,
        reason: String,
        fields: [String]
    ) -> WhisperRecognitionModelExpansionDecision {
        WhisperRecognitionModelExpansionDecision(
            modelID: modelID,
            isExpansionEligible: false,
            isDownloadEnabled: false,
            reason: reason,
            requiredProofFields: fields
        )
    }
}

nonisolated struct WhisperRecognitionPerformanceProfile: Equatable, Sendable {
    let deviceTier: DevicePerformanceTier
    let transcriptionWorkerCount: Int
    let stagePublishMinimumInterval: TimeInterval
    let firstProofClipLimit: TimeInterval
    let firstStableWindowDuration: TimeInterval
    let keepsPlaybackLaneIndependent: Bool
    let batchesDraftSubtitlePublishes: Bool

    init(
        deviceTier: DevicePerformanceTier,
        transcriptionWorkerCount: Int,
        stagePublishMinimumInterval: TimeInterval,
        firstProofClipLimit: TimeInterval,
        firstStableWindowDuration: TimeInterval,
        keepsPlaybackLaneIndependent: Bool,
        batchesDraftSubtitlePublishes: Bool
    ) {
        self.deviceTier = deviceTier
        self.transcriptionWorkerCount = transcriptionWorkerCount
        self.stagePublishMinimumInterval = stagePublishMinimumInterval
        self.firstProofClipLimit = firstProofClipLimit
        self.firstStableWindowDuration = firstStableWindowDuration
        self.keepsPlaybackLaneIndependent = keepsPlaybackLaneIndependent
        self.batchesDraftSubtitlePublishes = batchesDraftSubtitlePublishes
    }

    static func firstProof(for profile: DeviceResourceProfile) -> WhisperRecognitionPerformanceProfile {
        makeFirstProof(for: profile, effectiveTier: profile.performanceTier)
    }

    static func progressiveProof(
        for profile: DeviceResourceProfile,
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval
    ) -> WhisperRecognitionPerformanceProfile {
        let base = firstProof(for: profile)
        guard modelID == .mediumMultilingual,
              duration > base.firstProofClipLimit,
              profile.performanceTier == .high else {
            return base
        }
        return makeFirstProof(for: profile, effectiveTier: .medium)
    }

    /// Stable hardware baseline for a live adaptive job. Transient thermal/LPM
    /// limits are applied by `WhisperRecognitionResourceGovernor` at every
    /// decode boundary, so a job that began while hot can recover after the
    /// shared ten-second recovery window instead of remaining medium forever.
    static func adaptiveRuntimeProgressiveProof(
        for profile: DeviceResourceProfile,
        modelID: WhisperRecognitionModelID,
        duration: TimeInterval
    ) -> WhisperRecognitionPerformanceProfile {
        let hardwareTier = profile.hardwarePerformanceTier
        let base = makeFirstProof(for: profile, effectiveTier: hardwareTier)
        guard modelID == .mediumMultilingual,
              duration > base.firstProofClipLimit,
              hardwareTier == .high else {
            return base
        }
        return makeFirstProof(for: profile, effectiveTier: .medium)
    }

    func accuracyFirstLiveDraftPublishing(modelID: WhisperRecognitionModelID) -> WhisperRecognitionPerformanceProfile {
        WhisperRecognitionPerformanceProfile(
            deviceTier: deviceTier,
            transcriptionWorkerCount: transcriptionWorkerCount,
            stagePublishMinimumInterval: stagePublishMinimumInterval,
            firstProofClipLimit: firstProofClipLimit,
            firstStableWindowDuration: max(
                firstStableWindowDuration,
                Self.accuracyFirstMinimumLiveWindowDuration(for: modelID, tier: deviceTier)
            ),
            keepsPlaybackLaneIndependent: keepsPlaybackLaneIndependent,
            batchesDraftSubtitlePublishes: false
        )
    }

    func throttledForInteractivePlayback() -> WhisperRecognitionPerformanceProfile {
        WhisperRecognitionPerformanceProfile(
            deviceTier: deviceTier,
            transcriptionWorkerCount: 1,
            stagePublishMinimumInterval: max(stagePublishMinimumInterval, 0.45),
            firstProofClipLimit: firstProofClipLimit,
            firstStableWindowDuration: firstStableWindowDuration,
            keepsPlaybackLaneIndependent: keepsPlaybackLaneIndependent,
            batchesDraftSubtitlePublishes: false
        )
    }

    var runtimeProfile: SpeechRuntimePerformanceProfile {
        SpeechRuntimePerformanceProfile(
            deviceTier: deviceTier.speechRuntimeTier,
            transcriptionWorkerCount: transcriptionWorkerCount,
            stagePublishMinimumInterval: stagePublishMinimumInterval,
            firstProofClipLimit: firstProofClipLimit,
            firstStableWindowDuration: firstStableWindowDuration,
            keepsPlaybackLaneIndependent: keepsPlaybackLaneIndependent,
            batchesDraftSubtitlePublishes: batchesDraftSubtitlePublishes
        )
    }

    init(runtimeProfile: SpeechRuntimePerformanceProfile) {
        self.init(
            deviceTier: DevicePerformanceTier(runtimeTier: runtimeProfile.deviceTier),
            transcriptionWorkerCount: runtimeProfile.transcriptionWorkerCount,
            stagePublishMinimumInterval: runtimeProfile.stagePublishMinimumInterval,
            firstProofClipLimit: runtimeProfile.firstProofClipLimit,
            firstStableWindowDuration: runtimeProfile.firstStableWindowDuration,
            keepsPlaybackLaneIndependent: runtimeProfile.keepsPlaybackLaneIndependent,
            batchesDraftSubtitlePublishes: runtimeProfile.batchesDraftSubtitlePublishes
        )
    }

    private static func makeFirstProof(
        for profile: DeviceResourceProfile,
        effectiveTier: DevicePerformanceTier
    ) -> WhisperRecognitionPerformanceProfile {
        let workerCount: Int
        let publishInterval: TimeInterval
        let firstWindowDuration: TimeInterval
        switch effectiveTier {
        case .high:
            workerCount = min(4, max(2, profile.activeProcessorCount - 2))
            publishInterval = 0.25
            firstWindowDuration = 2
        case .medium:
            workerCount = min(2, max(1, profile.activeProcessorCount - 2))
            publishInterval = 0.35
            firstWindowDuration = 5
        case .low:
            workerCount = 1
            publishInterval = 0.5
            firstWindowDuration = 8
        }

        return WhisperRecognitionPerformanceProfile(
            deviceTier: effectiveTier,
            transcriptionWorkerCount: workerCount,
            stagePublishMinimumInterval: publishInterval,
            firstProofClipLimit: 60,
            firstStableWindowDuration: firstWindowDuration,
            keepsPlaybackLaneIndependent: true,
            batchesDraftSubtitlePublishes: true
        )
    }

    private static func accuracyFirstMinimumLiveWindowDuration(
        for modelID: WhisperRecognitionModelID,
        tier: DevicePerformanceTier
    ) -> TimeInterval {
        switch modelID {
        case .appleSpeechTranscriber:
            return tier == .low ? 8 : 5
        case .smallMultilingual:
            return tier == .low ? 8 : 5
        case .mediumMultilingual:
            return tier == .low ? 10 : 8
        case .largeMultilingual, .largeV3TurboSTT2:
            return tier == .low ? 12 : 8
        case .cohereTranscribe2Nano, .cohereTranscribe2, .deepgram, .elevenLabsScribe, .cartesiaInk:
            // STTUNI1213: these engines never run the WhisperKit live window;
            // the value only keeps the profile total.
            return tier == .low ? 8 : 5
        }
    }

    static let balancedFirstProof = WhisperRecognitionPerformanceProfile(
        deviceTier: .medium,
        transcriptionWorkerCount: 2,
        stagePublishMinimumInterval: 0.35,
        firstProofClipLimit: 60,
        firstStableWindowDuration: 8,
        keepsPlaybackLaneIndependent: true,
        batchesDraftSubtitlePublishes: true
    )
}

nonisolated struct WhisperRecognitionResourceGovernorDecision: Equatable, Sendable {
    let profile: WhisperRecognitionPerformanceProfile
    let policyID: String
    let isThrottled: Bool
}

nonisolated struct WhisperRecognitionResourceGovernorState: Equatable, Sendable {
    let playbackActive: Bool
    let editActive: Bool
    let interactionActive: Bool
    let thermalState: ProcessInfo.ThermalState
    let lowPowerModeEnabled: Bool
    let memoryPressureStage: String
    let prefersMaximumPerformance: Bool

    init(
        playbackActive: Bool,
        editActive: Bool,
        interactionActive: Bool = false,
        thermalState: ProcessInfo.ThermalState = .nominal,
        lowPowerModeEnabled: Bool = false,
        memoryPressureStage: String = "normal",
        prefersMaximumPerformance: Bool = false
    ) {
        self.playbackActive = playbackActive
        self.editActive = editActive
        self.interactionActive = interactionActive
        self.thermalState = thermalState
        self.lowPowerModeEnabled = lowPowerModeEnabled
        self.memoryPressureStage = Self.normalizedMemoryPressureStage(memoryPressureStage)
        self.prefersMaximumPerformance = prefersMaximumPerformance
    }

    nonisolated static let idle = WhisperRecognitionResourceGovernorState(
        playbackActive: false,
        editActive: false,
        interactionActive: false,
        thermalState: .nominal,
        lowPowerModeEnabled: false,
        memoryPressureStage: "normal",
        prefersMaximumPerformance: false
    )

    nonisolated static func normalizedMemoryPressureStage(_ stage: String) -> String {
        switch stage {
        case "normal", "warning", "critical":
            return stage
        default:
            return "normal"
        }
    }
}

nonisolated enum WhisperRecognitionResourceGovernor {
    static func governedProfile(
        baseProfile: WhisperRecognitionPerformanceProfile,
        modelID _: WhisperRecognitionModelID,
        playbackActive: Bool,
        editActive: Bool,
        interactionActive: Bool = false,
        thermalState: ProcessInfo.ThermalState = .nominal,
        lowPowerModeEnabled: Bool = false,
        memoryPressureStage: String = "normal",
        prefersMaximumPerformance: Bool = false
    ) -> WhisperRecognitionResourceGovernorDecision {
        let decision = SpeechRuntimeResourceGovernor.decision(
            baseProfile: baseProfile.runtimeProfile,
            state: SpeechRuntimeResourceState(
                playbackActive: playbackActive,
                editActive: editActive,
                interactionActive: interactionActive,
                thermalState: thermalState.speechRuntimeState,
                lowPowerModeEnabled: lowPowerModeEnabled,
                memoryPressureStage: SpeechRuntimeMemoryPressureStage(
                    rawValue: WhisperRecognitionResourceGovernorState
                        .normalizedMemoryPressureStage(memoryPressureStage)
                ) ?? .normal,
                prefersMaximumPerformance: prefersMaximumPerformance
            )
        )
        return WhisperRecognitionResourceGovernorDecision(
            profile: WhisperRecognitionPerformanceProfile(runtimeProfile: decision.profile),
            policyID: decision.policyID,
            isThrottled: decision.isThrottled
        )
    }

    static func governedProfile(
        baseProfile: WhisperRecognitionPerformanceProfile,
        modelID: WhisperRecognitionModelID,
        state: WhisperRecognitionResourceGovernorState
    ) -> WhisperRecognitionResourceGovernorDecision {
        governedProfile(
            baseProfile: baseProfile,
            modelID: modelID,
            playbackActive: state.playbackActive,
            editActive: state.editActive,
            interactionActive: state.interactionActive,
            thermalState: state.thermalState,
            lowPowerModeEnabled: state.lowPowerModeEnabled,
            memoryPressureStage: state.memoryPressureStage,
            prefersMaximumPerformance: state.prefersMaximumPerformance
        )
    }

}

private extension DevicePerformanceTier {
    nonisolated var speechRuntimeTier: SpeechRuntimePerformanceTier {
        switch self {
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        }
    }

    nonisolated init(runtimeTier: SpeechRuntimePerformanceTier) {
        switch runtimeTier {
        case .low: self = .low
        case .medium: self = .medium
        case .high: self = .high
        }
    }
}

private extension ProcessInfo.ThermalState {
    nonisolated var speechRuntimeState: SpeechRuntimeThermalState {
        switch self {
        case .nominal: return .nominal
        case .fair: return .fair
        case .serious: return .serious
        case .critical: return .critical
        @unknown default: return .serious
        }
    }
}

nonisolated enum WhisperRecognitionWindowStrategyID: String, CaseIterable, Codable, Sendable {
    case wholeFile = "whole_file"
    case window180Seconds = "window_180s"
    case window600Seconds = "window_600s"
    case adaptiveWindow = "adaptive_window"
    /// Publish cadence stays exactly where `adaptiveWindow` puts it, but
    /// consecutive publish windows are decoded together inside one long
    /// acoustic window with a hysteresis overlap and previous-text prompt
    /// conditioning. See `WhisperRecognitionProgressivePlanner`.
    case aggregatedContextWindow = "aggregated_context_window"

    /// The compiled-in default.
    ///
    /// 2026-07-28, build 658, physical iPad A/B on the same 28-minute media
    /// (`handoff/01.06.26-658-20260728T170723Z/reports/stt-ab-comparison.json`):
    /// `adaptiveWindow` produced **730** cues, `aggregatedContextWindow`
    /// produced **3** — 208 of 209 window probes recorded
    /// `produced_cue_count: 0`. Aggregation therefore ships **off** and stays
    /// off until a device run proves the long-window path again.
    static let defaultStrategy: WhisperRecognitionWindowStrategyID = perPublishWindowDecodeStrategy

    /// The pre-aggregation path: one decoder invocation per publish window.
    /// This is exactly the behaviour the 2026-07-28 device probe measured
    /// (8s abutting slices, `overlap_sec: 0`, no carried context).
    static let perPublishWindowDecodeStrategy: WhisperRecognitionWindowStrategyID = .adaptiveWindow

    /// The opt-in long-context path guarded by `aggregatedDecodeEnvironmentKey`.
    static let aggregatedDecodeStrategy: WhisperRecognitionWindowStrategyID = .aggregatedContextWindow

    /// Opt-in switch for the aggregated decode path.
    ///
    /// Aggregation changes recognized text and regressed it to near zero on the
    /// 658 device A/B, so it is now **opt-in**: only
    /// `AISS_WHISPER_AGGREGATED_DECODE=1` selects
    /// `aggregatedDecodeStrategy`. Unset, `0` and every other value keep
    /// `perPublishWindowDecodeStrategy`, with no rebuild either way. Same
    /// `getenv` shape as `AISS_WAVEFORM_PARALLEL_DECODE` and
    /// `AISS_NLE_WIDGET_HOST_FENCE`, only with the polarity that makes the
    /// proven path the default.
    ///
    /// Both lanes emit `stt_window_accuracy_probe` with the same schema
    /// (`decode_window_sec` / `publish_window_sec` / `decode_overlap_sec` /
    /// `prompt_context_char_count`), so one recognition run on each lane is a
    /// complete A/B.
    static let aggregatedDecodeEnvironmentKey = "AISS_WHISPER_AGGREGATED_DECODE"

    static let productionStrategy: WhisperRecognitionWindowStrategyID = {
        guard let raw = getenv(aggregatedDecodeEnvironmentKey) else { return defaultStrategy }
        return resolvedProductionStrategy(String(cString: raw))
    }()

    /// Pure resolver behind `productionStrategy`, so the switch itself is
    /// testable without touching the process environment. Fail-closed: anything
    /// that is not an explicit opt-in stays on the proven per-publish-window
    /// path.
    static func resolvedProductionStrategy(_ rawValue: String?) -> WhisperRecognitionWindowStrategyID {
        guard let rawValue else { return defaultStrategy }
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "on", aggregatedDecodeStrategy.rawValue:
            return aggregatedDecodeStrategy
        default:
            return defaultStrategy
        }
    }

    /// Opt-in switch for `<|startofprev|>` previous-text conditioning inside the
    /// aggregated decode path.
    ///
    /// Aggregation (long acoustic decode windows) and prompt conditioning
    /// (carrying the previous window's transcript) were landed together in 658
    /// and are two independent experiments. The 660 device run proved the prompt
    /// is what breaks decoding — `WhisperRecognitionPromptContextPolicy`
    /// `.timestampRulesFilterSelfDisables` documents the exact framework
    /// mechanism — while the unprompted decode window in the same run decoded
    /// normally. So the acoustic aggregation stays reachable on its own and the
    /// prompt needs its own explicit opt-in.
    ///
    /// Same fail-closed `getenv` shape as `aggregatedDecodeEnvironmentKey`:
    /// only `AISS_WHISPER_PROMPT_CONTEXT=1` turns it on.
    static let promptContextEnvironmentKey = "AISS_WHISPER_PROMPT_CONTEXT"

    static let productionCarriesPromptContext: Bool = {
        guard let raw = getenv(promptContextEnvironmentKey) else { return false }
        return resolvedCarriesPromptContext(String(cString: raw))
    }()

    /// Pure resolver behind `productionCarriesPromptContext`.
    static func resolvedCarriesPromptContext(_ rawValue: String?) -> Bool {
        guard let rawValue else { return false }
        switch rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }

    var defaultWindowDuration: TimeInterval {
        switch self {
        case .wholeFile:
            return 0
        case .window180Seconds, .adaptiveWindow, .aggregatedContextWindow:
            return 180
        case .window600Seconds:
            return 600
        }
    }

    /// Whether publish windows are grouped into longer decode windows.
    var aggregatesDecodeContext: Bool {
        self == .aggregatedContextWindow
    }

    /// The publish-window planner this strategy reuses. The aggregated strategy
    /// is deliberately identical to `adaptiveWindow` at the publish level, so
    /// the UI cadence and every probe `window_index` stay comparable.
    var publishWindowPlanningStrategy: WhisperRecognitionWindowStrategyID {
        self == .aggregatedContextWindow ? .adaptiveWindow : self
    }

    static func normalized(_ rawValue: String?) -> WhisperRecognitionWindowStrategyID? {
        guard let rawValue else { return nil }
        let normalized = rawValue
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
        guard !normalized.isEmpty else { return nil }
        return Self(rawValue: normalized)
    }
}

nonisolated enum WhisperRecognitionModelInstallState: String, Codable, Equatable, Sendable {
    case missing
    case downloading
    case installed
    case deleting
    case failed
}

nonisolated struct WhisperRecognitionModelRecord: Equatable, Sendable {
    let modelID: WhisperRecognitionModelID
    let state: WhisperRecognitionModelInstallState
    let localURL: URL?
    let checksum: String?
    let checksumSource: String?
    let updatedAt: Date
}

nonisolated enum WhisperRecognitionModelChecksumSource {
    static let artifactDigest = "artifact_digest"
    static let cachedInstallInfo = "cached_install_info"
}

nonisolated struct WhisperRecognitionModelDownloadPlan: Equatable, Sendable {
    let modelID: WhisperRecognitionModelID
    let runtimeVariant: String
    let modelRepository: String
    let requiresChecksumVerification: Bool
    let storesInAppContainer: Bool
    let downloadsExecutableCode: Bool
}

nonisolated enum WhisperRecognitionModelChecksum {
    static let algorithm = SpeechRuntimeModelChecksum.algorithm

    static func digest(
        for url: URL,
        excludingRelativePaths excludedRelativePaths: Set<String> = []
    ) throws -> String {
        try SpeechRuntimeModelChecksum.digest(
            for: url,
            excludingRelativePaths: excludedRelativePaths
        )
    }

    static func byteCount(
        for url: URL,
        excludingRelativePaths excludedRelativePaths: Set<String> = []
    ) throws -> Int {
        try SpeechRuntimeModelChecksum.byteCount(
            for: url,
            excludingRelativePaths: excludedRelativePaths
        )
    }

    static func relativePath(for fileURL: URL, under directoryURL: URL) throws -> String {
        try SpeechRuntimeModelChecksum.relativePath(for: fileURL, under: directoryURL)
    }
}

actor WhisperRecognitionModelStore {
    private let runtimeStore: SpeechRuntimeModelStore

    init(clock: @escaping @Sendable () -> Date = Date.init) {
        runtimeStore = SpeechRuntimeModelStore(clock: clock)
    }

    func record(for modelID: WhisperRecognitionModelID) async -> WhisperRecognitionModelRecord {
        // STTUNI1213: a Cohere or cloud model has no record in this store.
        guard let runtimeID = modelID.speechRuntimeID else {
            return WhisperRecognitionModelRecord(
                modelID: modelID,
                state: .missing,
                localURL: nil,
                checksum: nil,
                checksumSource: nil,
                updatedAt: Date()
            )
        }
        let record = await runtimeStore.record(for: runtimeID)
        return WhisperRecognitionModelRecord(
            modelID: modelID,
            state: WhisperRecognitionModelInstallState(runtimeState: record.state),
            localURL: record.localURL,
            checksum: record.checksum,
            checksumSource: record.checksumSource,
            updatedAt: record.updatedAt
        )
    }

    func downloadPlan(for modelID: WhisperRecognitionModelID) async -> WhisperRecognitionModelDownloadPlan? {
        guard let runtimeID = modelID.speechRuntimeID else { return nil }
        let plan = await runtimeStore.downloadPlan(for: runtimeID)
        return WhisperRecognitionModelDownloadPlan(
            modelID: modelID,
            runtimeVariant: plan.runtimeVariant,
            modelRepository: plan.modelRepository,
            requiresChecksumVerification: plan.requiresChecksumVerification,
            storesInAppContainer: plan.storesInAppContainer,
            downloadsExecutableCode: plan.downloadsExecutableCode
        )
    }

    func markDownloading(_ modelID: WhisperRecognitionModelID) async {
        guard let runtimeID = modelID.speechRuntimeID else { return }
        await runtimeStore.markDownloading(runtimeID)
    }

    func markInstalled(
        _ modelID: WhisperRecognitionModelID,
        localURL: URL,
        checksum: String,
        checksumSource: String = WhisperRecognitionModelChecksumSource.artifactDigest
    ) async {
        guard let runtimeID = modelID.speechRuntimeID else { return }
        await runtimeStore.markInstalled(
            runtimeID,
            localURL: localURL,
            checksum: checksum,
            checksumSource: checksumSource
        )
    }

    func delete(_ modelID: WhisperRecognitionModelID) async {
        guard let runtimeID = modelID.speechRuntimeID else { return }
        await runtimeStore.delete(runtimeID)
    }
}

extension WhisperRecognitionModelID {
    /// `nil` for the Cohere and cloud list entries (STTUNI1213): they are not
    /// models of the WhisperKit/Apple runtime store.
    nonisolated var speechRuntimeID: SpeechRuntimeModelID? {
        switch self {
        case .appleSpeechTranscriber: return .appleSpeechTranscriber
        case .smallMultilingual: return .smallMultilingual
        case .mediumMultilingual: return .mediumMultilingual
        case .largeMultilingual: return .largeMultilingual
        case .largeV3TurboSTT2: return .largeV3TurboSTT2
        case .cohereTranscribe2Nano, .cohereTranscribe2, .deepgram, .elevenLabsScribe, .cartesiaInk:
            return nil
        }
    }
}

private extension WhisperRecognitionModelInstallState {
    nonisolated init(runtimeState: SpeechRuntimeModelInstallState) {
        switch runtimeState {
        case .missing: self = .missing
        case .downloading: self = .downloading
        case .installed: self = .installed
        case .deleting: self = .deleting
        case .failed: self = .failed
        }
    }
}
