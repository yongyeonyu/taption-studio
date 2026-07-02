@preconcurrency import AVFoundation
import CryptoKit
import Foundation

nonisolated enum WhisperRecognitionBackendID: String, CaseIterable, Codable, Sendable {
    case whisperKit = "whisperkit"
    case appleSpeechAnalyzer = "apple_speech_analyzer"
    case appleSFSpeechOnDevice = "apple_sfspeech_on_device"
    case whisperCpp = "whisper_cpp"
    case sherpaOnnx = "sherpa_onnx"
    case sherpaNcnn = "sherpa_ncnn"
    case vosk
    case speechSwift = "speech_swift"
    case picovoice
}

nonisolated enum WhisperRecognitionAcceleration: String, Codable, Sendable {
    case coreML = "core_ml"
    case appleSpeech = "apple_speech"
    case coreMLOrCPU = "core_ml_or_cpu"
    case onnx
    case ncnn
    case cpu
    case vendorSDK = "vendor_sdk"
    case unknown
}

nonisolated enum WhisperRecognitionNetworkPolicy: String, Codable, Sendable {
    case offlineRuntime = "offline_runtime"
    case staticResourceDownload = "static_resource_download"
    case notAllowedForV1 = "not_allowed_for_v1"
}

nonisolated struct WhisperRecognitionBackendDescriptor: Equatable, Codable, Sendable {
    let id: WhisperRecognitionBackendID
    let displayName: String
    let acceleration: WhisperRecognitionAcceleration
    let networkPolicy: WhisperRecognitionNetworkPolicy
    let supportsTimestamps: Bool
    let supportsStreaming: Bool
    let isPrimaryV1Candidate: Bool
    let releaseGate: String
}

nonisolated enum WhisperRecognitionBackendCatalog {
    static let primaryBackendID: WhisperRecognitionBackendID = .whisperKit

    static let descriptors: [WhisperRecognitionBackendDescriptor] = [
        WhisperRecognitionBackendDescriptor(
            id: .whisperKit,
            displayName: "WhisperKit",
            acceleration: .coreML,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: false,
            isPrimaryV1Candidate: true,
            releaseGate: "small_model_real_device_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .appleSpeechAnalyzer,
            displayName: "Apple SpeechAnalyzer",
            acceleration: .appleSpeech,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "ios26_device_locale_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .appleSFSpeechOnDevice,
            displayName: "Apple SFSpeechRecognizer On-Device",
            acceleration: .appleSpeech,
            networkPolicy: .offlineRuntime,
            supportsTimestamps: false,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "on_device_locale_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .whisperCpp,
            displayName: "whisper.cpp",
            acceleration: .coreMLOrCPU,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: false,
            isPrimaryV1Candidate: false,
            releaseGate: "native_integration_size_license_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .sherpaOnnx,
            displayName: "sherpa-onnx",
            acceleration: .onnx,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "onnx_size_quality_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .sherpaNcnn,
            displayName: "sherpa-ncnn",
            acceleration: .ncnn,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "ncnn_quality_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .vosk,
            displayName: "Vosk",
            acceleration: .cpu,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "quality_benchmark_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .speechSwift,
            displayName: "Speech Swift",
            acceleration: .unknown,
            networkPolicy: .staticResourceDownload,
            supportsTimestamps: true,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "maturity_release_safety_proof"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .picovoice,
            displayName: "Picovoice",
            acceleration: .vendorSDK,
            networkPolicy: .offlineRuntime,
            supportsTimestamps: true,
            supportsStreaming: true,
            isPrimaryV1Candidate: false,
            releaseGate: "commercial_license_approval"
        )
    ]

    static var primary: WhisperRecognitionBackendDescriptor {
        descriptor(for: primaryBackendID)!
    }

    static func descriptor(for id: WhisperRecognitionBackendID) -> WhisperRecognitionBackendDescriptor? {
        descriptors.first { $0.id == id }
    }

    static var v1RuntimeCandidates: [WhisperRecognitionBackendDescriptor] {
        descriptors.filter { $0.networkPolicy != .notAllowedForV1 }
    }
}

nonisolated enum WhisperRecognitionBackendSpikeReadiness: String, Codable, Sendable {
    case currentPrimaryProofPassed = "current_primary_proof_passed"
    case requiresOSDeviceSpike = "requires_os_device_spike"
    case requiresOnDeviceLocaleProof = "requires_on_device_locale_proof"
    case requiresNativeIntegration = "requires_native_integration"
    case requiresPackageIntegration = "requires_package_integration"
    case requiresCommercialApproval = "requires_commercial_approval"
    case rejectedForV1 = "rejected_for_v1"
}

nonisolated struct WhisperRecognitionBackendSpikeReport: Equatable, Codable, Sendable {
    let backendID: WhisperRecognitionBackendID
    let displayName: String
    let sourceReference: String
    let licenseStatus: String
    let minimumOSStatus: String
    let offlineNetworkBehavior: String
    let koreanEnglishSupportStatus: String
    let modelSizeStorageStatus: String
    let timestampSupportStatus: String
    let recognitionModeStatus: String
    let accelerationPath: WhisperRecognitionAcceleration
    let realDeviceProofStatus: String
    let subtitlePackagingCompatibility: String
    let readiness: WhisperRecognitionBackendSpikeReadiness
    let currentBuildRunnable: Bool
    let releaseCandidateEligible: Bool
    let sameClipProofPath: String?
    let baselineProofRunID: String?
    let blockerSummary: String
}

nonisolated enum WhisperRecognitionBackendSpikeCatalog {
    static func reports(
        sameClipProofPath: String? = nil,
        baselineProofRunID: String? = nil
    ) -> [WhisperRecognitionBackendSpikeReport] {
        WhisperRecognitionBackendCatalog.descriptors.map { descriptor in
            report(
                for: descriptor,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID
            )
        }
    }

    static func releaseCandidateIDs(
        sameClipProofPath: String? = nil,
        baselineProofRunID: String? = nil
    ) -> [WhisperRecognitionBackendID] {
        reports(
            sameClipProofPath: sameClipProofPath,
            baselineProofRunID: baselineProofRunID
        )
        .filter(\.releaseCandidateEligible)
        .map(\.backendID)
    }

    private static func report(
        for descriptor: WhisperRecognitionBackendDescriptor,
        sameClipProofPath: String?,
        baselineProofRunID: String?
    ) -> WhisperRecognitionBackendSpikeReport {
        switch descriptor.id {
        case .whisperKit:
            return WhisperRecognitionBackendSpikeReport(
                backendID: descriptor.id,
                displayName: descriptor.displayName,
                sourceReference: "https://github.com/argmaxinc/argmax-oss-swift",
                licenseStatus: "open_source_notice_review_required",
                minimumOSStatus: "current_taption_device_proof_available",
                offlineNetworkBehavior: descriptor.networkPolicy.rawValue,
                koreanEnglishSupportStatus: "small_multilingual_real_clip_proof_available",
                modelSizeStorageStatus: "small_model_download_checksum_required",
                timestampSupportStatus: descriptor.supportsTimestamps ? "segment_timestamps_supported" : "missing_timestamps",
                recognitionModeStatus: descriptor.supportsStreaming ? "streaming" : "batch_with_progressive_windows",
                accelerationPath: descriptor.acceleration,
                realDeviceProofStatus: baselineProofRunID ?? "required",
                subtitlePackagingCompatibility: "passes_current_taption_packaging",
                readiness: .currentPrimaryProofPassed,
                currentBuildRunnable: true,
                releaseCandidateEligible: true,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Primary baseline; keep comparing alternatives against speed, quality, storage, privacy, and App Review risk."
            )
        case .appleSpeechAnalyzer:
            return blockedReport(
                descriptor,
                sourceReference: "https://developer.apple.com/documentation/speech/speechanalyzer",
                licenseStatus: "apple_framework",
                minimumOSStatus: "iOS_26_device_and_sdk_proof_required",
                supportStatus: "locale_and_long_video_timestamp_proof_required",
                modelSizeStorageStatus: "apple_managed_assets_or_static_resources_need_device_proof",
                readiness: .requiresOSDeviceSpike,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Requires iOS 26 device/API spike before it can compete with WhisperKit."
            )
        case .appleSFSpeechOnDevice:
            return blockedReport(
                descriptor,
                sourceReference: "Apple Speech framework SFSpeechRecognizer",
                licenseStatus: "apple_framework",
                minimumOSStatus: "current_sdk_available_but_locale_device_proof_required",
                supportStatus: "supportsOnDeviceRecognition_and_Korean_English_locale_proof_required",
                modelSizeStorageStatus: "apple_managed",
                readiness: .requiresOnDeviceLocaleProof,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Must prove no server fallback, locale availability, and subtitle-grade timing on the same clip."
            )
        case .whisperCpp:
            return blockedReport(
                descriptor,
                sourceReference: "https://github.com/ggml-org/whisper.cpp",
                licenseStatus: "open_source_license_and_binary_size_review_required",
                minimumOSStatus: "native_iOS_bridge_required",
                supportStatus: "Korean_English_quality_and_timestamp_parity_proof_required",
                modelSizeStorageStatus: "model_bundle_or_download_manifest_required",
                readiness: .requiresNativeIntegration,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Needs native integration, binary-size review, model manifest, and same-clip speed/quality proof."
            )
        case .sherpaOnnx:
            return blockedReport(
                descriptor,
                sourceReference: "https://k2-fsa.github.io/sherpa/onnx/index.html",
                licenseStatus: "open_source_license_and_onnx_runtime_review_required",
                minimumOSStatus: "iOS_package_integration_required",
                supportStatus: "Korean_English_model_quality_proof_required",
                modelSizeStorageStatus: "onnx_runtime_and_model_size_proof_required",
                readiness: .requiresPackageIntegration,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Needs ONNX runtime footprint and Korean subtitle quality proof before release consideration."
            )
        case .sherpaNcnn:
            return blockedReport(
                descriptor,
                sourceReference: "https://github.com/k2-fsa/sherpa-ncnn",
                licenseStatus: "open_source_license_review_required",
                minimumOSStatus: "iOS_package_integration_required",
                supportStatus: "Korean_English_model_quality_proof_required",
                modelSizeStorageStatus: "ncnn_model_size_proof_required",
                readiness: .requiresPackageIntegration,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Needs lightweight iOS package integration and subtitle-grade Korean proof."
            )
        case .vosk:
            return blockedReport(
                descriptor,
                sourceReference: "https://github.com/alphacep/vosk-api",
                licenseStatus: "open_source_license_review_required",
                minimumOSStatus: "iOS_package_integration_required",
                supportStatus: "Korean_English_quality_may_lag_whisper_family",
                modelSizeStorageStatus: "offline_model_size_proof_required",
                readiness: .requiresPackageIntegration,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Useful offline baseline only after quality and timestamp proof."
            )
        case .speechSwift:
            return blockedReport(
                descriptor,
                sourceReference: "Speech Swift / Soniqo candidate",
                licenseStatus: "package_maturity_and_license_review_required",
                minimumOSStatus: "package_integration_required",
                supportStatus: "maturity_quality_timestamp_proof_required",
                modelSizeStorageStatus: "model_and_runtime_size_unknown",
                readiness: .requiresPackageIntegration,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Emerging package; must prove maturity before release path."
            )
        case .picovoice:
            return blockedReport(
                descriptor,
                sourceReference: "Picovoice Leopard/Cheetah",
                licenseStatus: "commercial_terms_approval_required",
                minimumOSStatus: "vendor_sdk_integration_required",
                supportStatus: "Korean_English_and_timestamp_proof_required",
                modelSizeStorageStatus: "vendor_model_size_and_cost_approval_required",
                readiness: .requiresCommercialApproval,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Commercial dependency; requires owner approval before engineering spike."
            )
        }
    }

    private static func blockedReport(
        _ descriptor: WhisperRecognitionBackendDescriptor,
        sourceReference: String,
        licenseStatus: String,
        minimumOSStatus: String,
        supportStatus: String,
        modelSizeStorageStatus: String,
        readiness: WhisperRecognitionBackendSpikeReadiness,
        sameClipProofPath: String?,
        baselineProofRunID: String?,
        blockerSummary: String
    ) -> WhisperRecognitionBackendSpikeReport {
        WhisperRecognitionBackendSpikeReport(
            backendID: descriptor.id,
            displayName: descriptor.displayName,
            sourceReference: sourceReference,
            licenseStatus: licenseStatus,
            minimumOSStatus: minimumOSStatus,
            offlineNetworkBehavior: descriptor.networkPolicy.rawValue,
            koreanEnglishSupportStatus: supportStatus,
            modelSizeStorageStatus: modelSizeStorageStatus,
            timestampSupportStatus: descriptor.supportsTimestamps ? "candidate_claims_timestamp_support_requires_proof" : "timestamp_gap_requires_workaround",
            recognitionModeStatus: descriptor.supportsStreaming ? "streaming_candidate_requires_proof" : "batch_candidate_requires_proof",
            accelerationPath: descriptor.acceleration,
            realDeviceProofStatus: "missing_same_clip_device_proof",
            subtitlePackagingCompatibility: "must_emit_taption_draft_packets_before_release",
            readiness: readiness,
            currentBuildRunnable: false,
            releaseCandidateEligible: false,
            sameClipProofPath: sameClipProofPath,
            baselineProofRunID: baselineProofRunID,
            blockerSummary: blockerSummary
        )
    }
}

nonisolated enum WhisperRecognitionModelID: String, CaseIterable, Codable, Hashable, Sendable {
    case smallMultilingual = "small_multilingual"
    case mediumMultilingual = "medium_multilingual"
    case largeMultilingual = "large_multilingual"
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
}

nonisolated struct WhisperRecognitionEnsembleIndicator: Equatable, Codable, Sendable {
    let lane: WhisperRecognitionEnsembleLane
    let status: WhisperRecognitionEnsembleLaneStatus

    var compactLabel: String {
        "\(lane.rawValue) \(status.rawValue)"
    }
}

nonisolated struct WhisperRecognitionMenuState: Equatable, Sendable {
    var selectedModelID: WhisperRecognitionModelID
    var installedModelIDs: Set<WhisperRecognitionModelID>
    var modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo]
    var usesSTT2Candidate: Bool
    var phase: WhisperRecognitionMenuPhase
    var progressFraction: Double
    var detailText: String
    var ensembleIndicators: [WhisperRecognitionEnsembleIndicator]

    init(
        selectedModelID: WhisperRecognitionModelID = .smallMultilingual,
        installedModelIDs: Set<WhisperRecognitionModelID> = [],
        modelInstallInfosByID: [WhisperRecognitionModelID: WhisperRecognitionModelInstallInfo] = [:],
        usesSTT2Candidate: Bool = false,
        phase: WhisperRecognitionMenuPhase = .idle,
        progressFraction: Double = 0,
        detailText: String = "Whisper ready",
        ensembleIndicators: [WhisperRecognitionEnsembleIndicator] = WhisperRecognitionMenuState.defaultEnsembleIndicators
    ) {
        self.selectedModelID = selectedModelID
        self.installedModelIDs = installedModelIDs
        self.modelInstallInfosByID = modelInstallInfosByID
        self.usesSTT2Candidate = usesSTT2Candidate
        self.phase = phase
        self.progressFraction = min(1, max(0, progressFraction))
        self.detailText = detailText
        self.ensembleIndicators = ensembleIndicators
    }

    var isRecognitionRunning: Bool {
        phase == .recognizing
    }

    var isSelectedModelInstalled: Bool {
        installedModelIDs.contains(selectedModelID)
    }

    var selectedModelInstallInfo: WhisperRecognitionModelInstallInfo? {
        modelInstallInfosByID[selectedModelID]
    }

    var isSelectedModelUpdateAvailable: Bool {
        selectedModelInstallInfo?.isUpdateAvailable == true
    }

    static let defaultEnsembleIndicators: [WhisperRecognitionEnsembleIndicator] = [
        WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .off),
        WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .off),
        WhisperRecognitionEnsembleIndicator(lane: .vad, status: .on)
    ]

    var compactEnsembleStatusText: String {
        ensembleIndicators.map(\.compactLabel).joined(separator: " · ")
    }
}

nonisolated struct WhisperRecognitionModelInstallInfo: Equatable, Codable, Sendable {
    let modelID: WhisperRecognitionModelID
    let runtimeVariant: String
    let modelRepository: String
    let installedVersion: String
    let availableVersion: String
    let checksum: String
    let installedAtISO8601: String
    let localPathTail: String

    var isUpdateAvailable: Bool {
        !installedVersion.isEmpty
            && !availableVersion.isEmpty
            && installedVersion != availableVersion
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
        runtimeModelID: .largeMultilingual,
        runtimeVariant: "openai_whisper-large-v3-v20240930_626MB",
        modelRepository: "argmaxinc/whisperkit-coreml",
        licenseMetadataStatus: "source_license_mit_checked_2026-06-28_release_review_required",
        releaseGate: "candidate_metadata_only"
    )
}

nonisolated enum WhisperRecognitionModelGate: String, Codable, Sendable {
    case firstProof = "first_proof"
    case blockedUntilSmallProof = "blocked_until_small_proof"
    case blockedUntilManifestProof = "blocked_until_manifest_proof"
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
    let isRuntimeDownloadSupported: Bool

    var isEnabledForFirstProof: Bool {
        gate == .firstProof
    }

    var availableVersion: String {
        runtimeVariant
    }
}

nonisolated enum WhisperRecognitionModelCatalog {
    static let descriptors: [WhisperRecognitionModelDescriptor] = [
        WhisperRecognitionModelDescriptor(
            id: .smallMultilingual,
            displayName: "Small Multilingual",
            family: "Whisper",
            runtimeVariant: "openai_whisper-small",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .firstProof,
            requiresChecksum: true,
            isRuntimeDownloadSupported: true
        ),
        WhisperRecognitionModelDescriptor(
            id: .mediumMultilingual,
            displayName: "Medium Multilingual",
            family: "Whisper",
            runtimeVariant: "openai_whisper-medium",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .blockedUntilManifestProof,
            requiresChecksum: true,
            isRuntimeDownloadSupported: false
        ),
        WhisperRecognitionModelDescriptor(
            id: .largeMultilingual,
            displayName: "Large Multilingual",
            family: "Whisper",
            runtimeVariant: "openai_whisper-large-v3-v20240930_626MB",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .blockedUntilSmallProof,
            requiresChecksum: true,
            isRuntimeDownloadSupported: true
        )
    ]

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
        case .largeMultilingual:
            return largeDecision(modelID: modelID, smallProof: smallProof)
        }
    }

    private static func mediumDecision(
        modelID: WhisperRecognitionModelID,
        manifest: WhisperRecognitionModelManifest?,
        downloadProof: WhisperRecognitionModelDownloadProof?
    ) -> WhisperRecognitionModelExpansionDecision {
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
        case .smallMultilingual:
            return tier == .low ? 8 : 5
        case .mediumMultilingual:
            return tier == .low ? 10 : 8
        case .largeMultilingual:
            return tier == .low ? 12 : 8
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

    nonisolated static let idle = WhisperRecognitionResourceGovernorState(
        playbackActive: false,
        editActive: false
    )
}

nonisolated enum WhisperRecognitionResourceGovernor {
    static func governedProfile(
        baseProfile: WhisperRecognitionPerformanceProfile,
        modelID: WhisperRecognitionModelID,
        playbackActive: Bool,
        editActive: Bool
    ) -> WhisperRecognitionResourceGovernorDecision {
        let modelNeedsThrottle = modelID == .mediumMultilingual || modelID == .largeMultilingual
        let shouldThrottle = editActive || (playbackActive && modelNeedsThrottle)
        guard shouldThrottle else {
            return WhisperRecognitionResourceGovernorDecision(
                profile: baseProfile,
                policyID: "standard",
                isThrottled: false
            )
        }
        return WhisperRecognitionResourceGovernorDecision(
            profile: baseProfile.throttledForInteractivePlayback(),
            policyID: "interactive_throttle",
            isThrottled: true
        )
    }
}

nonisolated enum WhisperRecognitionWindowStrategyID: String, CaseIterable, Codable, Sendable {
    case wholeFile = "whole_file"
    case window180Seconds = "window_180s"
    case window600Seconds = "window_600s"
    case adaptiveWindow = "adaptive_window"

    static let defaultStrategy: WhisperRecognitionWindowStrategyID = .adaptiveWindow

    var defaultWindowDuration: TimeInterval {
        switch self {
        case .wholeFile:
            return 0
        case .window180Seconds, .adaptiveWindow:
            return 180
        case .window600Seconds:
            return 600
        }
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
    let updatedAt: Date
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
    static let algorithm = "sha256-directory-v1"

    static func digest(
        for url: URL,
        excludingRelativePaths excludedRelativePaths: Set<String> = []
    ) throws -> String {
        var hasher = SHA256()
        let fileURLs = try regularFileURLs(under: url)
        for fileURL in fileURLs {
            let relativePath = fileURL.path.replacingOccurrences(of: url.path + "/", with: "")
            if excludedRelativePaths.contains(relativePath) {
                continue
            }
            hasher.update(data: Data(relativePath.utf8))
            hasher.update(data: Data([0]))
            try update(&hasher, withContentsOf: fileURL)
            hasher.update(data: Data([0]))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func byteCount(
        for url: URL,
        excludingRelativePaths excludedRelativePaths: Set<String> = []
    ) throws -> Int {
        let fileURLs = try regularFileURLs(under: url)
        return try fileURLs.reduce(0) { partialCount, fileURL in
            let relativePath = fileURL.path.replacingOccurrences(of: url.path + "/", with: "")
            if excludedRelativePaths.contains(relativePath) {
                return partialCount
            }
            let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
            let size = (attributes[.size] as? NSNumber)?.intValue ?? 0
            return partialCount + size
        }
    }

    private static func regularFileURLs(under url: URL) throws -> [URL] {
        let resourceKeys: Set<URLResourceKey> = [.isRegularFileKey]
        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: Array(resourceKeys),
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }
        return try enumerator.compactMap { item in
            guard let fileURL = item as? URL else { return nil }
            let values = try fileURL.resourceValues(forKeys: resourceKeys)
            return values.isRegularFile == true ? fileURL : nil
        }
        .sorted { $0.path < $1.path }
    }

    private static func update(_ hasher: inout SHA256, withContentsOf fileURL: URL) throws {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        while true {
            let chunk = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
    }
}

actor WhisperRecognitionModelStore {
    private var records: [WhisperRecognitionModelID: WhisperRecognitionModelRecord] = [:]
    private let clock: @Sendable () -> Date

    init(clock: @escaping @Sendable () -> Date = Date.init) {
        self.clock = clock
    }

    func record(for modelID: WhisperRecognitionModelID) -> WhisperRecognitionModelRecord {
        records[modelID] ?? WhisperRecognitionModelRecord(
            modelID: modelID,
            state: .missing,
            localURL: nil,
            checksum: nil,
            updatedAt: clock()
        )
    }

    func downloadPlan(for modelID: WhisperRecognitionModelID) -> WhisperRecognitionModelDownloadPlan {
        let descriptor = WhisperRecognitionModelCatalog.descriptor(for: modelID)
        return WhisperRecognitionModelDownloadPlan(
            modelID: modelID,
            runtimeVariant: descriptor?.runtimeVariant ?? "",
            modelRepository: descriptor?.modelRepository ?? "",
            requiresChecksumVerification: descriptor?.requiresChecksum ?? true,
            storesInAppContainer: true,
            downloadsExecutableCode: false
        )
    }

    func markDownloading(_ modelID: WhisperRecognitionModelID) {
        records[modelID] = WhisperRecognitionModelRecord(
            modelID: modelID,
            state: .downloading,
            localURL: nil,
            checksum: nil,
            updatedAt: clock()
        )
    }

    func markInstalled(_ modelID: WhisperRecognitionModelID, localURL: URL, checksum: String) {
        records[modelID] = WhisperRecognitionModelRecord(
            modelID: modelID,
            state: .installed,
            localURL: localURL,
            checksum: checksum,
            updatedAt: clock()
        )
    }

    func delete(_ modelID: WhisperRecognitionModelID) {
        records[modelID] = WhisperRecognitionModelRecord(
            modelID: modelID,
            state: .missing,
            localURL: nil,
            checksum: nil,
            updatedAt: clock()
        )
    }
}

nonisolated struct WhisperRecognitionLanguageResolution: Equatable, Sendable {
    let requestedLocaleIdentifier: String?
    let resolvedLocaleIdentifier: String
    let source: String
}

nonisolated enum WhisperRecognitionLanguageResolver {
    private static let majorLanguageRepresentatives = [
        "ko": "ko-KR",
        "en": "en-US",
        "ja": "ja-JP",
        "zh": "zh-CN"
    ]

    static func resolve(
        requestedLocaleIdentifier: String?,
        systemLocaleIdentifier: String = Locale.current.identifier
    ) -> WhisperRecognitionLanguageResolution {
        if let requested = normalizedRepresentative(for: requestedLocaleIdentifier) {
            return WhisperRecognitionLanguageResolution(
                requestedLocaleIdentifier: requestedLocaleIdentifier,
                resolvedLocaleIdentifier: requested,
                source: "requested"
            )
        }
        if let system = normalizedRepresentative(for: systemLocaleIdentifier) {
            return WhisperRecognitionLanguageResolution(
                requestedLocaleIdentifier: requestedLocaleIdentifier,
                resolvedLocaleIdentifier: system,
                source: "system"
            )
        }
        return WhisperRecognitionLanguageResolution(
            requestedLocaleIdentifier: requestedLocaleIdentifier,
            resolvedLocaleIdentifier: "en-US",
            source: "fallback"
        )
    }

    private static func normalizedRepresentative(for localeIdentifier: String?) -> String? {
        guard let localeIdentifier else { return nil }
        let trimmed = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let major = trimmed.split(separator: "-").first.map(String.init)?.lowercased()
        return major.flatMap { majorLanguageRepresentatives[$0] }
    }
}

nonisolated enum WhisperAudioPreprocessingMode: String, Codable, CaseIterable, Sendable {
    case filterOff = "filter_off"
    case denoiseOnly = "denoise_only"
    case clearVoiceOnly = "clear_voice_only"
    case denoisePlusClearVoice = "denoise_plus_clear_voice"

    var appliesDenoise: Bool {
        self == .denoiseOnly || self == .denoisePlusClearVoice
    }

    var appliesClearVoice: Bool {
        self == .clearVoiceOnly || self == .denoisePlusClearVoice
    }

    var appliesProcessing: Bool {
        appliesDenoise || appliesClearVoice
    }
}

nonisolated struct WhisperAudioPreprocessingSettings: Equatable, Codable, Sendable {
    let targetSpeechRMSDBFS: Double
    let maxGainDB: Double
    let peakCeilingDBFS: Double
    let noiseGateRMSRatio: Double
    let noiseGateMaximumAmplitude: Double
    let noiseGateAttenuation: Double

    static let conservative = WhisperAudioPreprocessingSettings(
        targetSpeechRMSDBFS: -21,
        maxGainDB: 9,
        peakCeilingDBFS: -1,
        noiseGateRMSRatio: 0.35,
        noiseGateMaximumAmplitude: 0.018,
        noiseGateAttenuation: 0.55
    )
}

nonisolated struct WhisperAudioPreprocessingPlan: Equatable, Sendable {
    let mode: WhisperAudioPreprocessingMode
    let outputSampleRate: Int
    let channelCount: Int
    let modifiesSourceMedia: Bool
    let modifiesPlaybackAudio: Bool
    let deletesTemporaryAudioOnClose: Bool
    let settings: WhisperAudioPreprocessingSettings
}

nonisolated enum WhisperAudioPreprocessor {
    static func plan(
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings = .conservative
    ) -> WhisperAudioPreprocessingPlan {
        WhisperAudioPreprocessingPlan(
            mode: mode,
            outputSampleRate: 16_000,
            channelCount: 1,
            modifiesSourceMedia: false,
            modifiesPlaybackAudio: false,
            deletesTemporaryAudioOnClose: true,
            settings: settings
        )
    }
}

nonisolated struct WhisperRecognitionAudioProcessingMetrics: Equatable, Codable, Sendable {
    let mode: WhisperAudioPreprocessingMode
    let denoiseApplied: Bool
    let clearVoiceApplied: Bool
    let inputRMSDBFS: Double
    let outputRMSDBFS: Double
    let inputPeakDBFS: Double
    let outputPeakDBFS: Double
    let targetSpeechRMSDBFS: Double
    let peakCeilingDBFS: Double
    let noiseGateThresholdDBFS: Double
    let appliedGainDB: Double
    let limiterGuardApplied: Bool
    let processedAudioChanged: Bool
}

nonisolated private struct WhisperRecognitionSampleMetrics: Equatable, Sendable {
    let rms: Double
    let peak: Double
    let sampleCount: Int
}

nonisolated struct WhisperRecognitionAudioExtractionRequest: Equatable, Sendable {
    let sourceMediaURL: URL
    let outputDirectory: URL
    let maximumDuration: TimeInterval?
    let startTime: TimeInterval
    let preprocessingMode: WhisperAudioPreprocessingMode
    let preprocessingSettings: WhisperAudioPreprocessingSettings

    init(
        sourceMediaURL: URL,
        outputDirectory: URL,
        maximumDuration: TimeInterval?,
        startTime: TimeInterval = 0,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice,
        preprocessingSettings: WhisperAudioPreprocessingSettings = .conservative
    ) {
        self.sourceMediaURL = sourceMediaURL
        self.outputDirectory = outputDirectory
        self.maximumDuration = maximumDuration
        self.startTime = max(0, startTime)
        self.preprocessingMode = preprocessingMode
        self.preprocessingSettings = preprocessingSettings
    }
}

nonisolated struct WhisperRecognitionAudioExtractionResult: Equatable, Sendable {
    let sourceMediaURL: URL
    let rawAudioURL: URL
    let audioURL: URL
    let sourceStartTime: TimeInterval
    let requestedDuration: TimeInterval?
    let outputFileType: String
    let outputSampleRate: Int
    let channelCount: Int
    let preprocessingMetrics: WhisperRecognitionAudioProcessingMetrics

    var temporaryAudioURLs: [URL] {
        if rawAudioURL == audioURL {
            return [audioURL]
        }
        return [rawAudioURL, audioURL]
    }
}

actor WhisperRecognitionMediaAudioExtractor {
    private static let audioProcessingChunkFrameCount: AVAudioFrameCount = 16_384

    func extractAudio(
        request: WhisperRecognitionAudioExtractionRequest
    ) async throws -> WhisperRecognitionAudioExtractionResult {
        try FileManager.default.createDirectory(
            at: request.outputDirectory,
            withIntermediateDirectories: true
        )
        let outputURL = request.outputDirectory.appendingPathComponent(
            "WhisperRecognition-\(UUID().uuidString).caf"
        )
        if FileManager.default.fileExists(atPath: outputURL.path) {
            try FileManager.default.removeItem(at: outputURL)
        }

        let asset = AVURLAsset(url: request.sourceMediaURL)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else {
            throw WhisperRecognitionAudioExtractionError.noAudioTrack
        }
        let reader = try AVAssetReader(asset: asset)
        if let maximumDuration = request.maximumDuration {
            reader.timeRange = CMTimeRange(
                start: CMTime(seconds: request.startTime, preferredTimescale: 600),
                duration: CMTime(seconds: maximumDuration, preferredTimescale: 600)
            )
        } else if request.startTime > 0 {
            let duration = try await asset.load(.duration)
            reader.timeRange = CMTimeRange(
                start: CMTime(seconds: request.startTime, preferredTimescale: 600),
                end: duration
            )
        }
        let pcmSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
        let readerOutput = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: pcmSettings
        )
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        reader.add(readerOutput)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .caf)
        let writerInput = AVAssetWriterInput(
            mediaType: .audio,
            outputSettings: pcmSettings
        )
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        writer.add(writerInput)

        guard writer.startWriting(), reader.startReading() else {
            reader.cancelReading()
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        writer.startSession(atSourceTime: .zero)

        var didReadAllSamples = false
        while reader.status == .reading, !didReadAllSamples {
            if writerInput.isReadyForMoreMediaData {
                guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else {
                    didReadAllSamples = true
                    break
                }
                guard writerInput.append(sampleBuffer) else {
                    reader.cancelReading()
                    throw WhisperRecognitionAudioExtractionError.exportFailed
                }
            } else {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }

        guard reader.status == .completed || reader.status == .reading else {
            writer.cancelWriting()
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        writerInput.markAsFinished()
        guard await finishWriting(writer) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }
        let plan = WhisperAudioPreprocessor.plan(
            mode: request.preprocessingMode,
            settings: request.preprocessingSettings
        )
        let preprocessedAudio = try preprocessedAudio(
            rawAudioURL: outputURL,
            outputDirectory: request.outputDirectory,
            plan: plan
        )

        return WhisperRecognitionAudioExtractionResult(
            sourceMediaURL: request.sourceMediaURL,
            rawAudioURL: outputURL,
            audioURL: preprocessedAudio.audioURL,
            sourceStartTime: request.startTime,
            requestedDuration: request.maximumDuration,
            outputFileType: "caf",
            outputSampleRate: 16_000,
            channelCount: 1,
            preprocessingMetrics: preprocessedAudio.metrics
        )
    }

    private func finishWriting(_ writer: AVAssetWriter) async -> Bool {
        let writerBox = WhisperRecognitionAssetWriterBox(writer)
        return await withCheckedContinuation { continuation in
            writerBox.writer.finishWriting {
                continuation.resume(returning: writerBox.writer.status == .completed)
            }
        }
    }

    private func preprocessedAudio(
        rawAudioURL: URL,
        outputDirectory: URL,
        plan: WhisperAudioPreprocessingPlan
    ) throws -> (audioURL: URL, metrics: WhisperRecognitionAudioProcessingMetrics) {
        let inputMetrics = try measureSamples(at: rawAudioURL)
        let threshold = denoiseThreshold(for: inputMetrics.rms, settings: plan.settings)
        let clearVoiceGain = clearVoiceGain(
            inputRMS: inputMetrics.rms,
            inputPeak: inputMetrics.peak,
            mode: plan.mode,
            settings: plan.settings
        )
        let needsProcessedFile = plan.mode.appliesProcessing || clearVoiceGain != 1

        guard needsProcessedFile else {
            let metrics = audioProcessingMetrics(
                mode: plan.mode,
                settings: plan.settings,
                inputMetrics: inputMetrics,
                outputMetrics: inputMetrics,
                threshold: threshold,
                appliedGain: 1,
                processedAudioChanged: false
            )
            return (rawAudioURL, metrics)
        }

        let processedURL = outputDirectory.appendingPathComponent(
            "WhisperRecognitionProcessed-\(UUID().uuidString).caf"
        )
        if FileManager.default.fileExists(atPath: processedURL.path) {
            try FileManager.default.removeItem(at: processedURL)
        }

        let outputMetrics = try writeProcessedAudio(
            from: rawAudioURL,
            to: processedURL,
            mode: plan.mode,
            settings: plan.settings,
            denoiseThreshold: threshold,
            gain: clearVoiceGain
        )
        let metrics = audioProcessingMetrics(
            mode: plan.mode,
            settings: plan.settings,
            inputMetrics: inputMetrics,
            outputMetrics: outputMetrics,
            threshold: threshold,
            appliedGain: clearVoiceGain,
            processedAudioChanged: true
        )
        return (processedURL, metrics)
    }

    private func measureSamples(at url: URL) throws -> WhisperRecognitionSampleMetrics {
        let file = try AVAudioFile(forReading: url)
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: file.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }

        var sumSquares = 0.0
        var peak = 0.0
        var sampleCount = 0
        while file.framePosition < file.length {
            let remaining = file.length - file.framePosition
            let frameCount = AVAudioFrameCount(
                min(AVAudioFramePosition(Self.audioProcessingChunkFrameCount), remaining)
            )
            try file.read(into: buffer, frameCount: frameCount)
            accumulateSamples(
                in: buffer,
                sumSquares: &sumSquares,
                peak: &peak,
                sampleCount: &sampleCount
            )
        }
        return sampleMetrics(sumSquares: sumSquares, peak: peak, sampleCount: sampleCount)
    }

    private func writeProcessedAudio(
        from inputURL: URL,
        to outputURL: URL,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        denoiseThreshold: Double,
        gain: Double
    ) throws -> WhisperRecognitionSampleMetrics {
        let inputFile = try AVAudioFile(forReading: inputURL)
        let outputFile = try AVAudioFile(
            forWriting: outputURL,
            settings: recognitionPCMSettings(),
            commonFormat: .pcmFormatFloat32,
            interleaved: false
        )
        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: inputFile.processingFormat,
            frameCapacity: Self.audioProcessingChunkFrameCount
        ) else {
            throw WhisperRecognitionAudioExtractionError.exportFailed
        }

        let ceiling = amplitude(fromDBFS: settings.peakCeilingDBFS)
        var sumSquares = 0.0
        var peak = 0.0
        var sampleCount = 0
        while inputFile.framePosition < inputFile.length {
            let remaining = inputFile.length - inputFile.framePosition
            let frameCount = AVAudioFrameCount(
                min(AVAudioFramePosition(Self.audioProcessingChunkFrameCount), remaining)
            )
            try inputFile.read(into: buffer, frameCount: frameCount)
            processSamples(
                in: buffer,
                mode: mode,
                settings: settings,
                denoiseThreshold: denoiseThreshold,
                gain: gain,
                peakCeiling: ceiling
            )
            accumulateSamples(
                in: buffer,
                sumSquares: &sumSquares,
                peak: &peak,
                sampleCount: &sampleCount
            )
            try outputFile.write(from: buffer)
        }
        return sampleMetrics(sumSquares: sumSquares, peak: peak, sampleCount: sampleCount)
    }

    private func processSamples(
        in buffer: AVAudioPCMBuffer,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        denoiseThreshold: Double,
        gain: Double,
        peakCeiling: Double
    ) {
        guard let channelData = buffer.floatChannelData else { return }
        let channelCount = Int(buffer.format.channelCount)
        let frameLength = Int(buffer.frameLength)
        for channelIndex in 0..<channelCount {
            let samples = channelData[channelIndex]
            for frameIndex in 0..<frameLength {
                var sample = Double(samples[frameIndex])
                if mode.appliesDenoise, abs(sample) < denoiseThreshold {
                    sample *= settings.noiseGateAttenuation
                }
                sample *= gain
                sample = min(max(sample, -peakCeiling), peakCeiling)
                samples[frameIndex] = Float(sample)
            }
        }
    }

    private func accumulateSamples(
        in buffer: AVAudioPCMBuffer,
        sumSquares: inout Double,
        peak: inout Double,
        sampleCount: inout Int
    ) {
        guard let channelData = buffer.floatChannelData else { return }
        let channelCount = Int(buffer.format.channelCount)
        let frameLength = Int(buffer.frameLength)
        for channelIndex in 0..<channelCount {
            let samples = channelData[channelIndex]
            for frameIndex in 0..<frameLength {
                let sample = Double(samples[frameIndex])
                sumSquares += sample * sample
                peak = max(peak, abs(sample))
            }
        }
        sampleCount += frameLength * channelCount
    }

    private func sampleMetrics(
        sumSquares: Double,
        peak: Double,
        sampleCount: Int
    ) -> WhisperRecognitionSampleMetrics {
        guard sampleCount > 0 else {
            return WhisperRecognitionSampleMetrics(rms: 0, peak: 0, sampleCount: 0)
        }
        return WhisperRecognitionSampleMetrics(
            rms: sqrt(sumSquares / Double(sampleCount)),
            peak: peak,
            sampleCount: sampleCount
        )
    }

    private func clearVoiceGain(
        inputRMS: Double,
        inputPeak: Double,
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings
    ) -> Double {
        guard mode.appliesProcessing else { return 1 }

        var gain = 1.0
        if mode.appliesClearVoice, inputRMS > 0 {
            let target = amplitude(fromDBFS: settings.targetSpeechRMSDBFS)
            let maxGain = amplitude(fromDBFS: settings.maxGainDB)
            gain = min(max(target / inputRMS, 1), maxGain)
        }
        let ceiling = amplitude(fromDBFS: settings.peakCeilingDBFS)
        if inputPeak > 0, inputPeak * gain > ceiling {
            gain = min(gain, ceiling / inputPeak)
        }
        return max(0, gain)
    }

    private func denoiseThreshold(
        for rms: Double,
        settings: WhisperAudioPreprocessingSettings
    ) -> Double {
        min(settings.noiseGateMaximumAmplitude, max(0.001, rms * settings.noiseGateRMSRatio))
    }

    private func audioProcessingMetrics(
        mode: WhisperAudioPreprocessingMode,
        settings: WhisperAudioPreprocessingSettings,
        inputMetrics: WhisperRecognitionSampleMetrics,
        outputMetrics: WhisperRecognitionSampleMetrics,
        threshold: Double,
        appliedGain: Double,
        processedAudioChanged: Bool
    ) -> WhisperRecognitionAudioProcessingMetrics {
        WhisperRecognitionAudioProcessingMetrics(
            mode: mode,
            denoiseApplied: mode.appliesDenoise,
            clearVoiceApplied: mode.appliesClearVoice,
            inputRMSDBFS: dbfs(from: inputMetrics.rms),
            outputRMSDBFS: dbfs(from: outputMetrics.rms),
            inputPeakDBFS: dbfs(from: inputMetrics.peak),
            outputPeakDBFS: dbfs(from: outputMetrics.peak),
            targetSpeechRMSDBFS: settings.targetSpeechRMSDBFS,
            peakCeilingDBFS: settings.peakCeilingDBFS,
            noiseGateThresholdDBFS: dbfs(from: threshold),
            appliedGainDB: dbfs(fromGain: appliedGain),
            limiterGuardApplied: appliedGain < 1 || outputMetrics.peak >= amplitude(fromDBFS: settings.peakCeilingDBFS),
            processedAudioChanged: processedAudioChanged
        )
    }

    private func amplitude(fromDBFS value: Double) -> Double {
        pow(10, value / 20)
    }

    private func dbfs(from amplitude: Double) -> Double {
        guard amplitude > 0 else { return -120 }
        return max(-120, 20 * log10(amplitude))
    }

    private func dbfs(fromGain gain: Double) -> Double {
        guard gain > 0 else { return -120 }
        return 20 * log10(gain)
    }

    private func recognitionPCMSettings() -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: 16_000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
    }
}

nonisolated private struct WhisperRecognitionAssetWriterBox: @unchecked Sendable {
    let writer: AVAssetWriter

    init(_ writer: AVAssetWriter) {
        self.writer = writer
    }
}

nonisolated enum WhisperRecognitionAudioExtractionError: Error, Equatable, Sendable {
    case noAudioTrack
    case exportFailed
    case exportCancelled
}

nonisolated enum RecognitionStage: String, Codable, Sendable {
    case pending
    case modelLoading = "model_loading"
    case audioPreprocessing = "audio_preprocessing"
    case recognizing
    case packaging
    case completed
    case cancelled
    case failed
}

nonisolated struct RecognitionTimeRange: Equatable, Codable, Sendable {
    let start: TimeInterval
    let end: TimeInterval

    var duration: TimeInterval {
        max(0, end - start)
    }
}

nonisolated struct RecognitionStagePacket: Equatable, Sendable {
    let jobID: UUID
    let stage: RecognitionStage
    let progressFraction: Double
    let sequence: Int
}

nonisolated struct RecognitionWindowPacket: Equatable, Sendable {
    let jobID: UUID
    let windowID: UUID
    let timeRange: RecognitionTimeRange
    let stage: RecognitionStage
    let sequence: Int
}

nonisolated struct RecognitionStableRangePacket: Equatable, Sendable {
    let jobID: UUID
    let timeRange: RecognitionTimeRange
    let generatedThrough: TimeInterval
    let sequence: Int
}

nonisolated struct RecognitionDraftSubtitlePacket: Identifiable, Equatable, Sendable {
    let id: UUID
    let jobID: UUID
    let windowID: UUID?
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let speakerID: String?
    let isStable: Bool
    let sequence: Int

    init(
        id: UUID,
        jobID: UUID,
        windowID: UUID?,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        speakerID: String? = nil,
        isStable: Bool,
        sequence: Int
    ) {
        self.id = id
        self.jobID = jobID
        self.windowID = windowID
        self.start = start
        self.end = end
        self.text = text
        self.speakerID = speakerID
        self.isStable = isStable
        self.sequence = sequence
    }
}

nonisolated struct RecognitionResourceMetricPacket: Equatable, Sendable {
    let jobID: UUID
    let rtf: Double?
    let memoryBytes: Int?
    let batteryLevel: Double?
    let thermalState: String
    let sequence: Int
}

nonisolated struct WhisperRecognitionRequest: Equatable, Sendable {
    let mediaURL: URL
    let recognitionAudioURL: URL?
    let duration: TimeInterval
    let backendID: WhisperRecognitionBackendID
    let modelID: WhisperRecognitionModelID
    let requestedLocaleIdentifier: String?
    let preprocessingMode: WhisperAudioPreprocessingMode
}

nonisolated struct WhisperRecognitionJobPlan: Equatable, Sendable {
    let backend: WhisperRecognitionBackendDescriptor
    let model: WhisperRecognitionModelDescriptor
    let language: WhisperRecognitionLanguageResolution
    let audioPlan: WhisperAudioPreprocessingPlan
    let audioExtractionRequired: Bool
    let firstProofMaximumDuration: TimeInterval?
    let emitsImmutablePackets: Bool
    let commitEntryPoint: String
}

nonisolated enum WhisperRecognitionServiceError: Error, Equatable, Sendable {
    case unknownBackend
    case unknownModel
    case runtimeUnavailable
}

nonisolated struct WhisperRecognitionService {
    func makeJobPlan(
        request: WhisperRecognitionRequest,
        systemLocaleIdentifier: String = Locale.current.identifier
    ) throws -> WhisperRecognitionJobPlan {
        guard let backend = WhisperRecognitionBackendCatalog.descriptor(for: request.backendID) else {
            throw WhisperRecognitionServiceError.unknownBackend
        }
        guard let model = WhisperRecognitionModelCatalog.descriptor(for: request.modelID) else {
            throw WhisperRecognitionServiceError.unknownModel
        }
        return WhisperRecognitionJobPlan(
            backend: backend,
            model: model,
            language: WhisperRecognitionLanguageResolver.resolve(
                requestedLocaleIdentifier: request.requestedLocaleIdentifier,
                systemLocaleIdentifier: systemLocaleIdentifier
            ),
            audioPlan: WhisperAudioPreprocessor.plan(mode: request.preprocessingMode),
            audioExtractionRequired: request.recognitionAudioURL == nil,
            firstProofMaximumDuration: min(
                request.duration,
                WhisperRecognitionPerformanceProfile.balancedFirstProof.firstProofClipLimit
            ),
            emitsImmutablePackets: true,
            commitEntryPoint: "applySpeechAutoCaptionSegments"
        )
    }

    func startRecognition(request: WhisperRecognitionRequest) async throws -> AsyncStream<RecognitionStagePacket> {
        _ = try makeJobPlan(request: request)
        throw WhisperRecognitionServiceError.runtimeUnavailable
    }
}

nonisolated enum WhisperRecognitionEnsembleQualityMode: String, Codable, CaseIterable, Sendable {
    case fast
    case balanced
    case highQuality = "high_quality"
    case desktopLikeInternal = "desktop_like_internal"
}

nonisolated enum WhisperRecognitionEnsembleSelectedSource: String, Codable, Sendable {
    case stt1 = "STT1"
    case stt2 = "STT2"
    case merged = "MERGED"
    case userEdited = "USER_EDITED"
}

nonisolated struct WhisperRecognitionEnsembleGateDecision: Equatable, Codable, Sendable {
    let isAllowed: Bool
    let reason: String
    let warnings: [String]
    let staggeredExecution: Bool
    let laneIndicators: [WhisperRecognitionEnsembleIndicator]
}

nonisolated struct WhisperRecognitionEnsemblePlan: Equatable, Codable, Sendable {
    let qualityMode: WhisperRecognitionEnsembleQualityMode
    let backendID: WhisperRecognitionBackendID
    let stt1ModelID: WhisperRecognitionModelID
    let stt2ModelID: WhisperRecognitionModelID?
    let vadEnabled: Bool
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let preprocessingMode: WhisperAudioPreprocessingMode
    let gateDecision: WhisperRecognitionEnsembleGateDecision
}

nonisolated struct WhisperRecognitionEnsemblePlanner {
    static func plan(
        qualityMode: WhisperRecognitionEnsembleQualityMode,
        primaryModelID: WhisperRecognitionModelID = .smallMultilingual,
        secondaryModelID: WhisperRecognitionModelID? = nil,
        profile: DeviceResourceProfile,
        batteryLevel: Double? = nil,
        internalBetaEnabled: Bool,
        benchmarkProofAvailable: Bool,
        connectedDeviceResourceProofAvailable: Bool = false,
        backendReports: [WhisperRecognitionBackendSpikeReport] = WhisperRecognitionBackendSpikeCatalog.reports(
            sameClipProofPath: nil,
            baselineProofRunID: nil
        ),
        windowStrategyID: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        preprocessingMode: WhisperAudioPreprocessingMode = .denoisePlusClearVoice
    ) -> WhisperRecognitionEnsemblePlan {
        let stt2ModelID = resolvedSTT2ModelID(qualityMode: qualityMode, secondaryModelID: secondaryModelID)
        let vadEnabled = qualityMode == .highQuality || qualityMode == .desktopLikeInternal
        let decision = gateDecision(
            qualityMode: qualityMode,
            primaryModelID: primaryModelID,
            secondaryModelID: stt2ModelID,
            profile: profile,
            batteryLevel: batteryLevel,
            internalBetaEnabled: internalBetaEnabled,
            benchmarkProofAvailable: benchmarkProofAvailable,
            connectedDeviceResourceProofAvailable: connectedDeviceResourceProofAvailable,
            backendReports: backendReports,
            vadEnabled: vadEnabled
        )
        return WhisperRecognitionEnsemblePlan(
            qualityMode: qualityMode,
            backendID: .whisperKit,
            stt1ModelID: primaryModelID,
            stt2ModelID: stt2ModelID,
            vadEnabled: vadEnabled,
            windowStrategyID: windowStrategyID,
            preprocessingMode: preprocessingMode,
            gateDecision: decision
        )
    }

    private static func resolvedSTT2ModelID(
        qualityMode: WhisperRecognitionEnsembleQualityMode,
        secondaryModelID: WhisperRecognitionModelID?
    ) -> WhisperRecognitionModelID? {
        switch qualityMode {
        case .fast:
            return nil
        case .balanced, .highQuality, .desktopLikeInternal:
            return secondaryModelID ?? .smallMultilingual
        }
    }

    private static func gateDecision(
        qualityMode: WhisperRecognitionEnsembleQualityMode,
        primaryModelID: WhisperRecognitionModelID,
        secondaryModelID: WhisperRecognitionModelID?,
        profile: DeviceResourceProfile,
        batteryLevel: Double?,
        internalBetaEnabled: Bool,
        benchmarkProofAvailable: Bool,
        connectedDeviceResourceProofAvailable: Bool,
        backendReports: [WhisperRecognitionBackendSpikeReport],
        vadEnabled: Bool
    ) -> WhisperRecognitionEnsembleGateDecision {
        var warnings: [String] = []
        let stt1Supported = WhisperRecognitionModelCatalog.descriptor(for: primaryModelID)?.isEnabledForFirstProof == true
        let stt2Supported = secondaryModelID.flatMap {
            WhisperRecognitionModelCatalog.descriptor(for: $0)?.isEnabledForFirstProof
        } ?? false
        let primaryBackendReady = backendReports.contains {
            $0.backendID == .whisperKit && $0.releaseCandidateEligible
        }

        if !stt1Supported {
            return blocked(reason: "stt1_model_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if qualityMode == .fast {
            return WhisperRecognitionEnsembleGateDecision(
                isAllowed: true,
                reason: "single_model_fast_path",
                warnings: warnings,
                staggeredExecution: true,
                laneIndicators: [
                    WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .queued),
                    WhisperRecognitionEnsembleIndicator(lane: .stt2, status: .off),
                    WhisperRecognitionEnsembleIndicator(lane: .vad, status: .off)
                ]
            )
        }
        if !internalBetaEnabled {
            return blocked(reason: "internal_beta_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.lowPowerModeEnabled {
            return blocked(reason: "low_power_mode", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.thermalState == .serious || profile.thermalState == .critical {
            return blocked(reason: "thermal_state_\(profile.thermalState.rawValue)", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if let batteryLevel, batteryLevel <= 0.30 {
            return blocked(reason: "battery_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.performanceTier != .high {
            return blocked(reason: "device_tier_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if profile.physicalMemoryBytes < 7_000_000_000 {
            return blocked(reason: "memory_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if !benchmarkProofAvailable || !primaryBackendReady {
            return blocked(reason: "benchmark_proof_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if !connectedDeviceResourceProofAvailable {
            return blocked(
                reason: "connected_device_resource_proof_gate",
                vadEnabled: vadEnabled,
                hasSTT2: secondaryModelID != nil
            )
        }
        if !stt2Supported {
            return blocked(reason: "stt2_model_gate", vadEnabled: vadEnabled, hasSTT2: secondaryModelID != nil)
        }
        if secondaryModelID != nil {
            warnings.append("STT2 may increase heat, battery drain, memory use, and processing time.")
        }
        return WhisperRecognitionEnsembleGateDecision(
            isAllowed: true,
            reason: "eligible_high_tier_staggered_ensemble",
            warnings: warnings,
            staggeredExecution: true,
            laneIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .queued),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: secondaryModelID == nil ? .off : .queued),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: vadEnabled ? .queued : .off)
            ]
        )
    }

    private static func blocked(
        reason: String,
        vadEnabled: Bool,
        hasSTT2: Bool
    ) -> WhisperRecognitionEnsembleGateDecision {
        WhisperRecognitionEnsembleGateDecision(
            isAllowed: false,
            reason: reason,
            warnings: [],
            staggeredExecution: true,
            laneIndicators: [
                WhisperRecognitionEnsembleIndicator(lane: .stt1, status: .blocked),
                WhisperRecognitionEnsembleIndicator(lane: .stt2, status: hasSTT2 ? .blocked : .off),
                WhisperRecognitionEnsembleIndicator(lane: .vad, status: vadEnabled ? .blocked : .off)
            ]
        )
    }
}

nonisolated struct WhisperRecognitionEnsembleArtifactInput: Equatable, Sendable {
    let plan: WhisperRecognitionEnsemblePlan
    let stt1Rows: [WhisperRecognitionDraftRow]
    let stt2Rows: [WhisperRecognitionDraftRow]
    let vadRanges: [RecognitionTimeRange]
    let finalRows: [WhisperRecognitionDraftRow]
    let selectedSources: [WhisperRecognitionEnsembleSelectedSource]
    let mediaDuration: TimeInterval
    let batteryLevelAtStart: Double?
    let thermalStateAtStart: String
    let memoryBytesPeakSTT1: Int?
    let memoryBytesPeakSTT2: Int?
    let stt1ElapsedSeconds: TimeInterval?
    let stt2ElapsedSeconds: TimeInterval?
    let vadElapsedSeconds: TimeInterval?
}

nonisolated struct WhisperRecognitionEnsembleAssemblyResult: Equatable, Sendable {
    let finalRows: [WhisperRecognitionDraftRow]
    let selectedSources: [WhisperRecognitionEnsembleSelectedSource]
    let stt2VADAlignmentStatus: String
    let stt2VADAlignmentMaxErrorSeconds: TimeInterval
    let stt2SelectedSourceRatio: Double
}

nonisolated enum WhisperRecognitionEnsembleAssemblyPolicy {
    static let outputPolicy = "stt1_protected_stt2_vad_aligned_patch"
    static let minimumSTTOverlapRatio = 0.60
    static let maxSTT2VADAlignmentErrorSeconds: TimeInterval = 0.12

    static func assemble(
        stt1Rows: [WhisperRecognitionDraftRow],
        stt2Rows: [WhisperRecognitionDraftRow],
        vadRanges: [RecognitionTimeRange],
        minimumSTTOverlapRatio: Double = Self.minimumSTTOverlapRatio,
        maxSTT2VADAlignmentErrorSeconds: TimeInterval = Self.maxSTT2VADAlignmentErrorSeconds
    ) -> WhisperRecognitionEnsembleAssemblyResult {
        let orderedSTT2Rows = stt2Rows.sorted { lhs, rhs in
            if lhs.start == rhs.start { return lhs.end < rhs.end }
            return lhs.start < rhs.start
        }
        var selectedSources: [WhisperRecognitionEnsembleSelectedSource] = []
        var stt2VADErrors: [TimeInterval] = []
        let finalRows = stt1Rows.map { stt1Row in
            guard stt1Row.state != .userEdited,
                  let stt2Row = bestAlignedSTT2Row(
                    for: stt1Row,
                    stt2Rows: orderedSTT2Rows,
                    vadRanges: vadRanges,
                    minimumSTTOverlapRatio: minimumSTTOverlapRatio,
                    maxSTT2VADAlignmentErrorSeconds: maxSTT2VADAlignmentErrorSeconds
                  ) else {
                selectedSources.append(stt1Row.state == .userEdited ? .userEdited : .stt1)
                return stt1Row
            }
            selectedSources.append(.stt2)
            stt2VADErrors.append(stt2VADAlignmentError(row: stt2Row, vadRanges: vadRanges))
            return WhisperRecognitionDraftRow(
                id: stt1Row.id,
                start: stt1Row.start,
                end: stt1Row.end,
                text: stt2Row.text,
                speakerID: stt1Row.speakerID ?? stt2Row.speakerID,
                state: .finalized,
                sourceWindowID: stt1Row.sourceWindowID ?? stt2Row.sourceWindowID
            )
        }
        let stt2VADAlignmentMaxError = stt2VADErrors.max() ?? 0
        let stt2VADAlignmentStatus = stt2VADAlignmentMaxError <= maxSTT2VADAlignmentErrorSeconds ? "ok" : "failed"
        let selectedSTT2Count = selectedSources.filter { $0 == .stt2 }.count
        let stt2SelectedSourceRatio = selectedSources.isEmpty ? 0 : Double(selectedSTT2Count) / Double(selectedSources.count)
        return WhisperRecognitionEnsembleAssemblyResult(
            finalRows: finalRows,
            selectedSources: selectedSources,
            stt2VADAlignmentStatus: stt2VADAlignmentStatus,
            stt2VADAlignmentMaxErrorSeconds: stt2VADAlignmentMaxError,
            stt2SelectedSourceRatio: stt2SelectedSourceRatio
        )
    }

    private static func bestAlignedSTT2Row(
        for stt1Row: WhisperRecognitionDraftRow,
        stt2Rows: [WhisperRecognitionDraftRow],
        vadRanges: [RecognitionTimeRange],
        minimumSTTOverlapRatio: Double,
        maxSTT2VADAlignmentErrorSeconds: TimeInterval
    ) -> WhisperRecognitionDraftRow? {
        let stt1Text = stt1Row.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stt1Text.isEmpty,
              vadRanges.contains(where: { overlaps(stt1Row, range: $0) }) else {
            return nil
        }
        return stt2Rows
            .filter { stt2Row in
                let text = stt2Row.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty,
                      vadRanges.contains(where: { overlaps(stt2Row, range: $0) }) else {
                    return false
                }
                guard stt2VADAlignmentError(row: stt2Row, vadRanges: vadRanges) <= maxSTT2VADAlignmentErrorSeconds else {
                    return false
                }
                return overlapRatio(stt1Row, stt2Row) >= minimumSTTOverlapRatio
            }
            .min { lhs, rhs in
                overlapRatio(stt1Row, lhs) > overlapRatio(stt1Row, rhs)
            }
    }

    private static func overlaps(_ row: WhisperRecognitionDraftRow, range: RecognitionTimeRange) -> Bool {
        row.start < range.end && range.start < row.end
    }

    private static func overlapRatio(_ lhs: WhisperRecognitionDraftRow, _ rhs: WhisperRecognitionDraftRow) -> Double {
        let intersection = max(0, min(lhs.end, rhs.end) - max(lhs.start, rhs.start))
        let denominator = max(0.001, min(max(0, lhs.end - lhs.start), max(0, rhs.end - rhs.start)))
        return min(1, max(0, intersection / denominator))
    }

    private static func stt2VADAlignmentError(
        row: WhisperRecognitionDraftRow,
        vadRanges: [RecognitionTimeRange]
    ) -> TimeInterval {
        guard !vadRanges.isEmpty else { return .infinity }
        if vadRanges.contains(where: { overlaps(row, range: $0) }) {
            return 0
        }
        return vadRanges
            .map { range in
                if row.end <= range.start {
                    return range.start - row.end
                }
                return row.start - range.end
            }
            .map { max(0, $0) }
            .min() ?? .infinity
    }
}

nonisolated struct WhisperRecognitionEnsembleArtifactManifest: Codable, Equatable, Sendable {
    let schemaVersion: Int
    let ensembleEnabled: Bool
    let qualityMode: WhisperRecognitionEnsembleQualityMode
    let backendID: WhisperRecognitionBackendID
    let stt1ModelID: WhisperRecognitionModelID
    let stt2ModelID: WhisperRecognitionModelID?
    let vadEnabled: Bool
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let preprocessingMode: WhisperAudioPreprocessingMode
    let staggeredExecution: Bool
    let gateReason: String
    let mediaDuration: TimeInterval
    let batteryLevelAtStart: Double?
    let thermalStateAtStart: String
    let memoryBytesPeakSTT1: Int?
    let memoryBytesPeakSTT2: Int?
    let stt1ElapsedSeconds: TimeInterval?
    let stt2ElapsedSeconds: TimeInterval?
    let vadElapsedSeconds: TimeInterval?
    let selectedSourceCounts: [String: Int]
    let checksums: [String: String]
}

nonisolated struct WhisperRecognitionEnsembleArtifactResult: Equatable, Sendable {
    let recognitionDirectory: URL
    let stt1SRTURL: URL
    let stt2SRTURL: URL
    let vadJSONURL: URL
    let finalSRTURL: URL
    let manifestURL: URL
    let manifest: WhisperRecognitionEnsembleArtifactManifest
}

nonisolated enum WhisperRecognitionEnsembleArtifactWriter {
    static let recognitionDirectoryName = "Recognition"

    static func write(
        input: WhisperRecognitionEnsembleArtifactInput,
        projectDirectory: URL,
        fileManager: FileManager = .default
    ) throws -> WhisperRecognitionEnsembleArtifactResult {
        let recognitionDirectory = projectDirectory.appendingPathComponent(recognitionDirectoryName, isDirectory: true)
        try fileManager.createDirectory(at: recognitionDirectory, withIntermediateDirectories: true)

        let stt1URL = recognitionDirectory.appendingPathComponent("STT1.srt")
        let stt2URL = recognitionDirectory.appendingPathComponent("STT2.srt")
        let vadURL = recognitionDirectory.appendingPathComponent("VAD.json")
        let finalURL = recognitionDirectory.appendingPathComponent("final_assembled.srt")
        let manifestURL = recognitionDirectory.appendingPathComponent("ensemble_manifest.json")

        try srtString(rows: input.stt1Rows).write(to: stt1URL, atomically: true, encoding: .utf8)
        try srtString(rows: input.stt2Rows).write(to: stt2URL, atomically: true, encoding: .utf8)
        try vadData(ranges: input.vadRanges).write(to: vadURL, options: .atomic)
        try srtString(rows: input.finalRows).write(to: finalURL, atomically: true, encoding: .utf8)

        let checksums = try [
            "STT1.srt": sha256Hex(for: stt1URL),
            "STT2.srt": sha256Hex(for: stt2URL),
            "VAD.json": sha256Hex(for: vadURL),
            "final_assembled.srt": sha256Hex(for: finalURL)
        ]
        let manifest = WhisperRecognitionEnsembleArtifactManifest(
            schemaVersion: 1,
            ensembleEnabled: input.plan.gateDecision.isAllowed && input.plan.stt2ModelID != nil,
            qualityMode: input.plan.qualityMode,
            backendID: input.plan.backendID,
            stt1ModelID: input.plan.stt1ModelID,
            stt2ModelID: input.plan.stt2ModelID,
            vadEnabled: input.plan.vadEnabled,
            windowStrategyID: input.plan.windowStrategyID,
            preprocessingMode: input.plan.preprocessingMode,
            staggeredExecution: input.plan.gateDecision.staggeredExecution,
            gateReason: input.plan.gateDecision.reason,
            mediaDuration: input.mediaDuration,
            batteryLevelAtStart: input.batteryLevelAtStart,
            thermalStateAtStart: input.thermalStateAtStart,
            memoryBytesPeakSTT1: input.memoryBytesPeakSTT1,
            memoryBytesPeakSTT2: input.memoryBytesPeakSTT2,
            stt1ElapsedSeconds: input.stt1ElapsedSeconds,
            stt2ElapsedSeconds: input.stt2ElapsedSeconds,
            vadElapsedSeconds: input.vadElapsedSeconds,
            selectedSourceCounts: selectedSourceCounts(input.selectedSources),
            checksums: checksums
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: manifestURL, options: .atomic)

        return WhisperRecognitionEnsembleArtifactResult(
            recognitionDirectory: recognitionDirectory,
            stt1SRTURL: stt1URL,
            stt2SRTURL: stt2URL,
            vadJSONURL: vadURL,
            finalSRTURL: finalURL,
            manifestURL: manifestURL,
            manifest: manifest
        )
    }

    private static func selectedSourceCounts(
        _ sources: [WhisperRecognitionEnsembleSelectedSource]
    ) -> [String: Int] {
        sources.reduce(into: [:]) { counts, source in
            counts[source.rawValue, default: 0] += 1
        }
    }

    private static func vadData(ranges: [RecognitionTimeRange]) throws -> Data {
        let payload = ranges.map { ["start": $0.start, "end": $0.end] }
        return try JSONSerialization.data(
            withJSONObject: ["speech_ranges": payload],
            options: [.prettyPrinted, .sortedKeys]
        )
    }

    private static func srtString(rows: [WhisperRecognitionDraftRow]) -> String {
        rows.enumerated()
            .map { index, row in
                [
                    "\(index + 1)",
                    "\(srtTimestamp(row.start)) --> \(srtTimestamp(row.end))",
                    row.text.trimmingCharacters(in: .whitespacesAndNewlines),
                    ""
                ].joined(separator: "\n")
            }
            .joined(separator: "\n")
    }

    private static func srtTimestamp(_ time: TimeInterval) -> String {
        let milliseconds = max(0, Int((time * 1_000).rounded()))
        let hours = milliseconds / 3_600_000
        let minutes = (milliseconds % 3_600_000) / 60_000
        let seconds = (milliseconds % 60_000) / 1_000
        let millis = milliseconds % 1_000
        return String(format: "%02d:%02d:%02d,%03d", hours, minutes, seconds, millis)
    }

    private static func sha256Hex(for url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated enum WhisperRecognitionDraftState: String, Codable, Sendable {
    case pending
    case recognizing
    case stableDraft = "stable_draft"
    case userEdited = "user_edited"
    case finalized
    case failedRange = "failed_range"
}

nonisolated struct WhisperRecognitionDraftRow: Identifiable, Equatable, Sendable {
    let id: UUID
    let start: TimeInterval
    let end: TimeInterval
    let text: String
    let speakerID: String?
    let state: WhisperRecognitionDraftState
    let sourceWindowID: UUID?

    init(
        id: UUID,
        start: TimeInterval,
        end: TimeInterval,
        text: String,
        speakerID: String? = nil,
        state: WhisperRecognitionDraftState,
        sourceWindowID: UUID?
    ) {
        self.id = id
        self.start = start
        self.end = end
        self.text = text
        self.speakerID = speakerID
        self.state = state
        self.sourceWindowID = sourceWindowID
    }
}

nonisolated enum WhisperRecognitionSpeakerIDMapper {
    static func normalizedSpeakerID(_ rawSpeakerID: String?) -> String? {
        guard let rawSpeakerID else { return nil }
        let trimmed = rawSpeakerID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lowercased = trimmed.lowercased()
        let isSeparatorBasedLocalID = lowercased.contains("_") || lowercased.contains("-")
        if isSeparatorBasedLocalID {
            let digits = lowercased.filter(\.isNumber)
            if let zeroBasedIndex = Int(digits),
               SpeakerPresentation.slots.indices.contains(zeroBasedIndex) {
                return SpeakerPresentation.slots[zeroBasedIndex].id
            }
        }
        return SpeakerPresentation.normalizedID(rawSpeakerID)
    }
}

nonisolated struct WhisperRecognitionDirtyRange: Equatable, Sendable {
    let start: TimeInterval
    let end: TimeInterval
}

nonisolated struct WhisperRecognitionDraftTimelineSnapshot: Equatable, Sendable {
    let rows: [WhisperRecognitionDraftRow]
    let dirtyRanges: [WhisperRecognitionDirtyRange]
    let generatedThrough: TimeInterval?
}

nonisolated struct WhisperRecognitionProgressiveWindow: Identifiable, Equatable, Sendable {
    let id: UUID
    let timeRange: RecognitionTimeRange
    let sequence: Int
}

nonisolated struct WhisperRecognitionProgressivePlan: Equatable, Sendable {
    let jobID: UUID
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let effectiveWindowDuration: TimeInterval
    let firstStableWindowDuration: TimeInterval?
    let windows: [WhisperRecognitionProgressiveWindow]
    let publishMinimumInterval: TimeInterval
    let allowsInteractivePlaybackDuringRecognition: Bool
    let protectsUserEditedRows: Bool
}

nonisolated struct WhisperRecognitionProgressiveRuntimeMetrics: Equatable, Sendable {
    let audioExtractionElapsed: TimeInterval
    let clipAudioCacheElapsed: TimeInterval
    let usesClipAudioCache: Bool
    let vadElapsed: TimeInterval
    let transcriptionElapsed: TimeInterval
    let packagingElapsed: TimeInterval
    let windowElapsed: TimeInterval
    let batchWindowCount: Int
    let whisperAudioLoadingElapsed: TimeInterval?
    let whisperLogmelElapsed: TimeInterval?
    let whisperEncodingElapsed: TimeInterval?
    let whisperDecodingLoopElapsed: TimeInterval?
    let whisperDecodingWindowingElapsed: TimeInterval?
    let whisperFullPipelineElapsed: TimeInterval?
    let whisperRealTimeFactor: Double?
    let resourceGovernorPolicyID: String
    let resourceGovernorThrottled: Bool
    let resourceGovernorWorkerCount: Int
    let resourceGovernorPublishMinimumInterval: TimeInterval
    let resourceGovernorPlaybackActive: Bool
    let resourceGovernorEditActive: Bool

    init(
        audioExtractionElapsed: TimeInterval,
        clipAudioCacheElapsed: TimeInterval = 0,
        usesClipAudioCache: Bool = false,
        vadElapsed: TimeInterval = 0,
        transcriptionElapsed: TimeInterval,
        packagingElapsed: TimeInterval,
        windowElapsed: TimeInterval,
        batchWindowCount: Int = 1,
        whisperAudioLoadingElapsed: TimeInterval? = nil,
        whisperLogmelElapsed: TimeInterval? = nil,
        whisperEncodingElapsed: TimeInterval? = nil,
        whisperDecodingLoopElapsed: TimeInterval? = nil,
        whisperDecodingWindowingElapsed: TimeInterval? = nil,
        whisperFullPipelineElapsed: TimeInterval? = nil,
        whisperRealTimeFactor: Double? = nil,
        resourceGovernorPolicyID: String = "standard",
        resourceGovernorThrottled: Bool = false,
        resourceGovernorWorkerCount: Int = 0,
        resourceGovernorPublishMinimumInterval: TimeInterval = 0,
        resourceGovernorPlaybackActive: Bool = false,
        resourceGovernorEditActive: Bool = false
    ) {
        self.audioExtractionElapsed = audioExtractionElapsed
        self.clipAudioCacheElapsed = max(0, clipAudioCacheElapsed)
        self.usesClipAudioCache = usesClipAudioCache
        self.vadElapsed = max(0, vadElapsed)
        self.transcriptionElapsed = transcriptionElapsed
        self.packagingElapsed = packagingElapsed
        self.windowElapsed = windowElapsed
        self.batchWindowCount = max(1, batchWindowCount)
        self.whisperAudioLoadingElapsed = whisperAudioLoadingElapsed
        self.whisperLogmelElapsed = whisperLogmelElapsed
        self.whisperEncodingElapsed = whisperEncodingElapsed
        self.whisperDecodingLoopElapsed = whisperDecodingLoopElapsed
        self.whisperDecodingWindowingElapsed = whisperDecodingWindowingElapsed
        self.whisperFullPipelineElapsed = whisperFullPipelineElapsed
        self.whisperRealTimeFactor = whisperRealTimeFactor
        self.resourceGovernorPolicyID = resourceGovernorPolicyID
        self.resourceGovernorThrottled = resourceGovernorThrottled
        self.resourceGovernorWorkerCount = max(0, resourceGovernorWorkerCount)
        self.resourceGovernorPublishMinimumInterval = max(0, resourceGovernorPublishMinimumInterval)
        self.resourceGovernorPlaybackActive = resourceGovernorPlaybackActive
        self.resourceGovernorEditActive = resourceGovernorEditActive
    }
}

nonisolated struct WhisperRecognitionProgressiveSnapshotPacket: Equatable, Sendable {
    let jobID: UUID
    let windowID: UUID
    let windowRange: RecognitionTimeRange
    let snapshot: WhisperRecognitionDraftTimelineSnapshot
    let progress: WhisperRecognitionProgressState
    let sequence: Int
    let isFinal: Bool
    let windowStrategyID: WhisperRecognitionWindowStrategyID
    let plannedWindowCount: Int
    let effectiveWindowDuration: TimeInterval
    let audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics?
    let runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics?

    init(
        jobID: UUID,
        windowID: UUID,
        windowRange: RecognitionTimeRange,
        snapshot: WhisperRecognitionDraftTimelineSnapshot,
        progress: WhisperRecognitionProgressState,
        sequence: Int,
        isFinal: Bool,
        windowStrategyID: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        plannedWindowCount: Int = 0,
        effectiveWindowDuration: TimeInterval = 0,
        audioPreprocessingMetrics: WhisperRecognitionAudioProcessingMetrics? = nil,
        runtimeMetrics: WhisperRecognitionProgressiveRuntimeMetrics? = nil
    ) {
        self.jobID = jobID
        self.windowID = windowID
        self.windowRange = windowRange
        self.snapshot = snapshot
        self.progress = progress
        self.sequence = sequence
        self.isFinal = isFinal
        self.windowStrategyID = windowStrategyID
        self.plannedWindowCount = plannedWindowCount
        self.effectiveWindowDuration = effectiveWindowDuration
        self.audioPreprocessingMetrics = audioPreprocessingMetrics
        self.runtimeMetrics = runtimeMetrics
    }
}

nonisolated enum WhisperRecognitionProgressivePlanner {
    static func plan(
        jobID: UUID = UUID(),
        duration: TimeInterval,
        windowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile,
        windowStrategy: WhisperRecognitionWindowStrategyID = .defaultStrategy,
        vadSpeechRanges: [RecognitionTimeRange] = []
    ) -> WhisperRecognitionProgressivePlan {
        let clampedDuration = max(0, duration)
        let clampedWindowDuration = max(1, windowDuration > 0 ? windowDuration : windowStrategy.defaultWindowDuration)
        let effectiveWindowDuration = effectiveWindowDuration(
            strategy: windowStrategy,
            duration: clampedDuration,
            requestedWindowDuration: clampedWindowDuration,
            performanceProfile: performanceProfile
        )
        let firstWindowDuration = firstStableWindowDuration(
            strategy: windowStrategy,
            duration: clampedDuration,
            effectiveWindowDuration: effectiveWindowDuration,
            performanceProfile: performanceProfile
        )
        let windows = progressiveWindows(
            duration: clampedDuration,
            effectiveWindowDuration: effectiveWindowDuration,
            firstWindowDuration: firstWindowDuration,
            vadSpeechRanges: vadSpeechRanges
        )

        return WhisperRecognitionProgressivePlan(
            jobID: jobID,
            windowStrategyID: windowStrategy,
            effectiveWindowDuration: effectiveWindowDuration,
            firstStableWindowDuration: firstWindowDuration,
            windows: windows,
            publishMinimumInterval: performanceProfile.stagePublishMinimumInterval,
            allowsInteractivePlaybackDuringRecognition: performanceProfile.keepsPlaybackLaneIndependent,
            protectsUserEditedRows: true
        )
    }

    private static func progressiveWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        firstWindowDuration: TimeInterval?,
        vadSpeechRanges: [RecognitionTimeRange]
    ) -> [WhisperRecognitionProgressiveWindow] {
        let speechWindows = speechRangeWindows(
            duration: duration,
            effectiveWindowDuration: effectiveWindowDuration,
            vadSpeechRanges: vadSpeechRanges,
            minimumWindowDuration: firstWindowDuration ?? min(effectiveWindowDuration, 5)
        )
        if !speechWindows.isEmpty {
            return speechWindows
        }

        var windows: [WhisperRecognitionProgressiveWindow] = []
        var start: TimeInterval = 0
        var sequence = 1
        while start < duration {
            let end: TimeInterval
            if sequence == 1, let firstWindowDuration {
                end = min(duration, start + firstWindowDuration)
            } else if let firstWindowDuration,
                      start < effectiveWindowDuration,
                      firstWindowDuration < effectiveWindowDuration {
                end = min(duration, effectiveWindowDuration)
            } else {
                end = min(duration, start + effectiveWindowDuration)
            }
            windows.append(WhisperRecognitionProgressiveWindow(
                id: UUID(),
                timeRange: RecognitionTimeRange(start: start, end: end),
                sequence: sequence
            ))
            sequence += 1
            start = end
        }
        return windows
    }

    private static func speechRangeWindows(
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        vadSpeechRanges: [RecognitionTimeRange],
        minimumWindowDuration: TimeInterval,
        padding: TimeInterval = 1.25,
        mergeGapTolerance: TimeInterval = 2.0
    ) -> [WhisperRecognitionProgressiveWindow] {
        guard duration > 0, effectiveWindowDuration > 0 else { return [] }
        var normalizedRanges: [RecognitionTimeRange] = []
        normalizedRanges.reserveCapacity(vadSpeechRanges.count)
        for range in vadSpeechRanges {
            let start = max(0, min(duration, range.start - padding))
            let end = max(0, min(duration, range.end + padding))
            if end > start {
                normalizedRanges.append(RecognitionTimeRange(start: start, end: end))
            }
        }
        normalizedRanges.sort { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }
        guard !normalizedRanges.isEmpty else { return [] }

        var merged: [RecognitionTimeRange] = []
        for range in normalizedRanges {
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.start - last.end <= mergeGapTolerance {
                merged[merged.count - 1] = RecognitionTimeRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }

        let speechWindowMinimumDuration = min(
            effectiveWindowDuration,
            max(1, minimumWindowDuration)
        )
        let expandedRanges = mergeSpeechRanges(
            merged.map {
                expandedSpeechRange(
                    $0,
                    duration: duration,
                    minimumDuration: speechWindowMinimumDuration
                )
            },
            gapTolerance: 0
        )

        var windows: [WhisperRecognitionProgressiveWindow] = []
        var sequence = 1
        for range in expandedRanges {
            var start = range.start
            while start < range.end {
                var end = min(range.end, start + effectiveWindowDuration)
                if range.end - end > 0, range.end - end < speechWindowMinimumDuration {
                    end = range.end
                }
                windows.append(WhisperRecognitionProgressiveWindow(
                    id: UUID(),
                    timeRange: RecognitionTimeRange(start: start, end: end),
                    sequence: sequence
                ))
                sequence += 1
                start = end
            }
        }
        return windows
    }

    private static func mergeSpeechRanges(
        _ ranges: [RecognitionTimeRange],
        gapTolerance: TimeInterval
    ) -> [RecognitionTimeRange] {
        var merged: [RecognitionTimeRange] = []
        for range in ranges.sorted(by: { lhs, rhs in
            lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
        }) {
            guard range.end > range.start else { continue }
            guard let last = merged.last else {
                merged.append(range)
                continue
            }
            if range.start - last.end <= gapTolerance {
                merged[merged.count - 1] = RecognitionTimeRange(
                    start: last.start,
                    end: max(last.end, range.end)
                )
            } else {
                merged.append(range)
            }
        }
        return merged
    }

    private static func expandedSpeechRange(
        _ range: RecognitionTimeRange,
        duration: TimeInterval,
        minimumDuration: TimeInterval
    ) -> RecognitionTimeRange {
        let targetDuration = min(duration, max(0, minimumDuration))
        guard targetDuration > 0 else { return range }
        var start = max(0, min(duration, range.start))
        var end = max(start, min(duration, range.end))
        guard end - start < targetDuration else {
            return RecognitionTimeRange(start: start, end: end)
        }

        let halfDeficit = (targetDuration - (end - start)) / 2
        start = max(0, start - halfDeficit)
        end = min(duration, end + halfDeficit)
        let remainingDeficit = targetDuration - (end - start)
        if remainingDeficit > 0 {
            if start <= 0 {
                end = min(duration, end + remainingDeficit)
            } else if end >= duration {
                start = max(0, start - remainingDeficit)
            }
        }
        return RecognitionTimeRange(start: start, end: end)
    }

    private static func effectiveWindowDuration(
        strategy: WhisperRecognitionWindowStrategyID,
        duration: TimeInterval,
        requestedWindowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) -> TimeInterval {
        guard duration > 0 else { return 0 }
        switch strategy {
        case .wholeFile:
            return duration
        case .window180Seconds:
            return min(duration, 180)
        case .window600Seconds:
            return min(duration, 600)
        case .adaptiveWindow:
            let requested = min(duration, max(1, requestedWindowDuration))
            if duration > requested {
                return min(requested, adaptiveLongFormWindowDuration(for: performanceProfile.deviceTier))
            }
            return min(
                duration,
                min(
                    max(1, requestedWindowDuration),
                    adaptiveLiveDraftWindowDuration(for: performanceProfile.deviceTier)
                )
            )
        }
    }

    private static func adaptiveLongFormWindowDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 180
        case .medium:
            return 120
        case .low:
            return 60
        }
    }

    private static func adaptiveLiveDraftWindowDuration(for tier: DevicePerformanceTier) -> TimeInterval {
        switch tier {
        case .high:
            return 30
        case .medium:
            return 45
        case .low:
            return 60
        }
    }

    private static func firstStableWindowDuration(
        strategy: WhisperRecognitionWindowStrategyID,
        duration: TimeInterval,
        effectiveWindowDuration: TimeInterval,
        performanceProfile: WhisperRecognitionPerformanceProfile
    ) -> TimeInterval? {
        guard duration > 0, strategy != .wholeFile else { return nil }
        let firstStable = max(1, performanceProfile.firstStableWindowDuration)
        guard firstStable < effectiveWindowDuration else { return nil }
        return min(duration, firstStable)
    }
}

nonisolated struct WhisperRecognitionDraftTimelineController {
    private(set) var rows: [WhisperRecognitionDraftRow] = []
    private(set) var generatedThrough: TimeInterval?

    mutating func applyDraftPacket(_ packet: RecognitionDraftSubtitlePacket) -> WhisperRecognitionDraftTimelineSnapshot {
        let incoming = WhisperRecognitionDraftRow(
            id: packet.id,
            start: packet.start,
            end: packet.end,
            text: packet.text,
            speakerID: WhisperRecognitionSpeakerIDMapper.normalizedSpeakerID(packet.speakerID),
            state: packet.isStable ? .stableDraft : .recognizing,
            sourceWindowID: packet.windowID
        )

        if let index = rows.firstIndex(where: { $0.id == packet.id }) {
            guard rows[index].state != .userEdited else {
                return snapshot(dirtyRanges: [])
            }
            rows[index] = incoming
        } else {
            guard !rows.contains(where: { $0.state == .userEdited && Self.rangesOverlap($0, incoming) }) else {
                return snapshot(dirtyRanges: [])
            }
            rows.removeAll { row in
                row.state != .userEdited
                    && row.sourceWindowID == incoming.sourceWindowID
                    && Self.rangesOverlap(row, incoming)
            }
            rows.append(incoming)
        }
        rows.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return snapshot(dirtyRanges: [
            WhisperRecognitionDirtyRange(start: incoming.start, end: incoming.end)
        ])
    }

    mutating func applyStableRange(_ packet: RecognitionStableRangePacket) -> WhisperRecognitionDraftTimelineSnapshot {
        generatedThrough = max(generatedThrough ?? 0, packet.generatedThrough)
        rows = rows.map { row in
            let overlapsStableRange = row.end > packet.timeRange.start && row.start < packet.timeRange.end
            guard row.state != .userEdited,
                  overlapsStableRange else {
                return row
            }
            return WhisperRecognitionDraftRow(
                id: row.id,
                start: row.start,
                end: row.end,
                text: row.text,
                speakerID: row.speakerID,
                state: .stableDraft,
                sourceWindowID: row.sourceWindowID
            )
        }
        rows.removeAll { row in
            row.state == .recognizing && row.end <= (generatedThrough ?? 0)
        }
        return snapshot(dirtyRanges: [
            WhisperRecognitionDirtyRange(start: packet.timeRange.start, end: packet.timeRange.end)
        ])
    }

    mutating func markUserEdited(rowID: UUID, text: String) {
        guard let index = rows.firstIndex(where: { $0.id == rowID }) else { return }
        let row = rows[index]
            rows[index] = WhisperRecognitionDraftRow(
                id: row.id,
                start: row.start,
                end: row.end,
                text: text,
                speakerID: row.speakerID,
                state: .userEdited,
                sourceWindowID: row.sourceWindowID
            )
    }

    func finalizedSegments(sourceLabel: String) -> [SubtitleSegment] {
        rows
            .filter { row in
                switch row.state {
                case .stableDraft, .userEdited, .finalized:
                    return !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                case .pending, .recognizing, .failedRange:
                    return false
                }
            }
            .enumerated()
            .map { offset, row in
                SubtitleSegment(
                    index: offset + 1,
                    start: row.start,
                    end: max(row.start + 0.1, row.end),
                    text: row.text,
                    speaker: row.speakerID,
                    source: sourceLabel
                )
            }
    }

    private func snapshot(dirtyRanges: [WhisperRecognitionDirtyRange]) -> WhisperRecognitionDraftTimelineSnapshot {
        WhisperRecognitionDraftTimelineSnapshot(
            rows: rows,
            dirtyRanges: dirtyRanges,
            generatedThrough: generatedThrough
        )
    }

    private static func rangesOverlap(
        _ lhs: WhisperRecognitionDraftRow,
        _ rhs: WhisperRecognitionDraftRow
    ) -> Bool {
        lhs.end > rhs.start && lhs.start < rhs.end
    }
}

nonisolated struct WhisperRecognitionProgressiveDraftCoordinator {
    private(set) var timeline = WhisperRecognitionDraftTimelineController()
    private(set) var activeWindowID: UUID?
    private(set) var completedWindowIDs: Set<UUID> = []

    mutating func startWindow(_ window: WhisperRecognitionProgressiveWindow, jobID: UUID) -> RecognitionWindowPacket {
        activeWindowID = window.id
        return RecognitionWindowPacket(
            jobID: jobID,
            windowID: window.id,
            timeRange: window.timeRange,
            stage: .recognizing,
            sequence: window.sequence
        )
    }

    mutating func applyDraftPacket(_ packet: RecognitionDraftSubtitlePacket) -> WhisperRecognitionDraftTimelineSnapshot {
        timeline.applyDraftPacket(packet)
    }

    mutating func markUserEdited(rowID: UUID, text: String) {
        timeline.markUserEdited(rowID: rowID, text: text)
    }

    mutating func completeWindow(
        _ window: WhisperRecognitionProgressiveWindow,
        jobID: UUID
    ) -> WhisperRecognitionDraftTimelineSnapshot {
        completedWindowIDs.insert(window.id)
        if activeWindowID == window.id {
            activeWindowID = nil
        }
        return timeline.applyStableRange(RecognitionStableRangePacket(
            jobID: jobID,
            timeRange: window.timeRange,
            generatedThrough: window.timeRange.end,
            sequence: window.sequence
        ))
    }

    func finalizedSegments(sourceLabel: String) -> [SubtitleSegment] {
        timeline.finalizedSegments(sourceLabel: sourceLabel)
    }
}

nonisolated struct WhisperRecognitionTimingReport: Equatable, Sendable {
    let backendID: WhisperRecognitionBackendID
    let modelID: WhisperRecognitionModelID
    let audioDuration: TimeInterval
    let realTimeFactor: Double
    let fixedStageCost: TimeInterval
    let createdAt: Date
}

nonisolated struct WhisperRecognitionEstimate: Equatable, Sendable {
    let latestEstimate: TimeInterval
    let historyEstimate: TimeInterval
    let estimatedTotalSec: TimeInterval
}

nonisolated struct WhisperRecognitionEstimateStore {
    private(set) var reports: [WhisperRecognitionTimingReport] = []
    let maximumReportCount: Int

    init(maximumReportCount: Int = 100) {
        self.maximumReportCount = max(1, maximumReportCount)
    }

    mutating func record(_ report: WhisperRecognitionTimingReport) {
        reports.append(report)
        if reports.count > maximumReportCount {
            reports.removeFirst(reports.count - maximumReportCount)
        }
    }

    func estimate(
        backendID: WhisperRecognitionBackendID,
        modelID: WhisperRecognitionModelID,
        audioDuration: TimeInterval
    ) -> WhisperRecognitionEstimate? {
        let matching = reports.filter { $0.backendID == backendID && $0.modelID == modelID }
        guard let latest = matching.last else { return nil }
        let latestEstimate = latest.realTimeFactor * audioDuration + latest.fixedStageCost
        let averageRTF = matching.map(\.realTimeFactor).reduce(0, +) / Double(matching.count)
        let averageFixed = matching.map(\.fixedStageCost).reduce(0, +) / Double(matching.count)
        let historyEstimate = averageRTF * audioDuration + averageFixed
        return WhisperRecognitionEstimate(
            latestEstimate: latestEstimate,
            historyEstimate: historyEstimate,
            estimatedTotalSec: 0.5 * latestEstimate + 0.5 * historyEstimate
        )
    }
}

nonisolated struct WhisperRecognitionProgressState: Equatable, Sendable {
    let stage: RecognitionStage
    let fraction: Double
    let isComplete: Bool
}

nonisolated struct WhisperRecognitionProgressController {
    private(set) var state = WhisperRecognitionProgressState(stage: .pending, fraction: 0, isComplete: false)

    mutating func update(
        stage: RecognitionStage,
        completedDuration: TimeInterval,
        totalDuration: TimeInterval,
        assemblySucceeded: Bool = false
    ) -> WhisperRecognitionProgressState {
        let rawFraction: Double
        if assemblySucceeded {
            rawFraction = 1
        } else if totalDuration > 0 {
            rawFraction = min(0.985, max(0, completedDuration / totalDuration))
        } else {
            rawFraction = state.fraction
        }
        let nextFraction = max(state.fraction, rawFraction)
        state = WhisperRecognitionProgressState(
            stage: assemblySucceeded ? .completed : stage,
            fraction: nextFraction,
            isComplete: assemblySucceeded && nextFraction >= 1
        )
        return state
    }
}

nonisolated struct WhisperSubtitlePackagingProfile: Equatable, Codable, Sendable {
    let targetCompactChars: ClosedRange<Int>
    let hardMaxCompactChars: Int
    let hardMaxDurationSec: TimeInterval
    let minDurationSec: TimeInterval
    let maxCPS: Double
    let maxDisplayLines: Int
    let orphanLineMaxChars: Int
    let wordGapBreakSec: TimeInterval

    static let koreanInitial = WhisperSubtitlePackagingProfile(
        targetCompactChars: 16...22,
        hardMaxCompactChars: 24,
        hardMaxDurationSec: 5.5,
        minDurationSec: 0.2,
        maxCPS: 12,
        maxDisplayLines: 1,
        orphanLineMaxChars: 4,
        wordGapBreakSec: 0.65
    )
}

nonisolated enum WhisperSubtitlePackagingPolicy {
    static func sanitizedDrafts(
        from packets: [RecognitionDraftSubtitlePacket],
        profile: WhisperSubtitlePackagingProfile = .koreanInitial
    ) -> [RecognitionDraftSubtitlePacket] {
        let orderedPackets = packets.sorted { lhs, rhs in
            if lhs.start == rhs.start {
                return lhs.sequence < rhs.sequence
            }
            return lhs.start < rhs.start
        }

        var packaged: [RecognitionDraftSubtitlePacket] = []
        var previousEnd: TimeInterval = 0

        for packet in orderedPackets {
            let normalizedText = normalizedDisplayText(packet.text)
            guard !normalizedText.isEmpty else { continue }

            let textChunks = subtitleTextChunks(from: normalizedText, profile: profile)
            guard !textChunks.isEmpty else { continue }

            var nextStart = max(max(0, packet.start), previousEnd)
            let rawDuration = max(packet.end - max(0, packet.start), profile.minDurationSec * Double(textChunks.count))
            let durations = subtitleDurations(for: textChunks, rawDuration: rawDuration, profile: profile)

            for (splitIndex, chunk) in textChunks.enumerated() {
                let duration = durations.indices.contains(splitIndex) ? durations[splitIndex] : profile.minDurationSec
                let resolvedEnd = max(nextStart + profile.minDurationSec, nextStart + duration)
                packaged.append(RecognitionDraftSubtitlePacket(
                    id: splitIndex == 0 ? packet.id : splitID(for: packet.id, splitIndex: splitIndex),
                    jobID: packet.jobID,
                    windowID: packet.windowID,
                    start: nextStart,
                    end: resolvedEnd,
                    text: displayText(for: chunk, profile: profile),
                    speakerID: packet.speakerID,
                    isStable: packet.isStable,
                    sequence: splitSequence(base: packet.sequence, splitIndex: splitIndex)
                ))
                nextStart = resolvedEnd
                previousEnd = resolvedEnd
            }
        }

        return packaged
    }

    private static func normalizedDisplayText(_ text: String) -> String {
        text
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func subtitleTextChunks(
        from text: String,
        profile: WhisperSubtitlePackagingProfile
    ) -> [String] {
        let maximumChunkLength = max(1, profile.hardMaxCompactChars * max(1, profile.maxDisplayLines))
        return splitText(text, maximumCharacters: maximumChunkLength)
    }

    private static func displayText(
        for text: String,
        profile: WhisperSubtitlePackagingProfile
    ) -> String {
        let maximumLineLength = max(1, profile.hardMaxCompactChars)
        let lineLimit = max(1, profile.maxDisplayLines)
        let splitLines = splitText(text, maximumCharacters: maximumLineLength)
        let lines = (0..<min(lineLimit, splitLines.count)).map { splitLines[$0] }
        return rebalanceOrphanLine(lines, profile: profile).joined(separator: "\n")
    }

    private static func splitText(_ text: String, maximumCharacters: Int) -> [String] {
        let normalized = normalizedDisplayText(text)
        guard !normalized.isEmpty else { return [] }

        var chunks: [String] = []
        var current = ""
        for word in normalized.split(separator: " ").map(String.init) {
            if word.count > maximumCharacters {
                if !current.isEmpty {
                    chunks.append(current)
                    current = ""
                }
                chunks.append(contentsOf: splitLongToken(word, maximumCharacters: maximumCharacters))
                continue
            }

            if current.isEmpty {
                current = word
            } else if current.count + 1 + word.count <= maximumCharacters {
                current += " " + word
            } else {
                chunks.append(current)
                current = word
            }
        }

        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }

    private static func splitLongToken(_ token: String, maximumCharacters: Int) -> [String] {
        guard maximumCharacters > 0 else { return [token] }
        var chunks: [String] = []
        var current = ""
        for character in token {
            if current.count >= maximumCharacters {
                chunks.append(current)
                current = ""
            }
            current.append(character)
        }
        if !current.isEmpty {
            chunks.append(current)
        }
        return chunks
    }

    private static func rebalanceOrphanLine(
        _ lines: [String],
        profile: WhisperSubtitlePackagingProfile
    ) -> [String] {
        guard lines.count == 2,
              lines[1].count <= profile.orphanLineMaxChars,
              lines[0].count > profile.targetCompactChars.lowerBound
        else {
            return lines
        }

        var firstLine = lines[0]
        var secondLine = lines[1]
        while secondLine.count <= profile.orphanLineMaxChars,
              firstLine.count > profile.targetCompactChars.lowerBound,
              secondLine.count < profile.hardMaxCompactChars,
              let character = firstLine.popLast() {
            secondLine.insert(character, at: secondLine.startIndex)
        }
        return [
            firstLine.trimmingCharacters(in: .whitespaces),
            secondLine.trimmingCharacters(in: .whitespaces)
        ].filter { !$0.isEmpty }
    }

    private static func subtitleDurations(
        for chunks: [String],
        rawDuration: TimeInterval,
        profile: WhisperSubtitlePackagingProfile
    ) -> [TimeInterval] {
        guard !chunks.isEmpty else { return [] }

        let cappedMaximum = profile.hardMaxDurationSec * Double(chunks.count)
        let baseDurations = chunks.map { chunk in
            min(
                profile.hardMaxDurationSec,
                max(profile.minDurationSec, Double(chunk.count) / max(0.1, profile.maxCPS))
            )
        }
        let baseTotal = baseDurations.reduce(0, +)
        let targetTotal = min(cappedMaximum, max(rawDuration, baseTotal))
        var durations = baseDurations
        var remaining = max(0, targetTotal - baseTotal)

        while remaining > 0.0001 {
            var distributed = false
            for index in durations.indices where remaining > 0.0001 {
                let capacity = max(0, profile.hardMaxDurationSec - durations[index])
                guard capacity > 0 else { continue }
                let increment = min(capacity, remaining / Double(chunks.count))
                durations[index] += increment
                remaining -= increment
                distributed = true
            }
            if !distributed { break }
        }

        return durations
    }

    private static func splitID(for id: UUID, splitIndex: Int) -> UUID {
        let source = "\(id.uuidString)#\(splitIndex)"
        let digest = SHA256.hash(data: Data(source.utf8))
        let bytes = Array(digest.prefix(16))
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5],
            bytes[6], bytes[7],
            bytes[8], bytes[9],
            bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }

    private static func splitSequence(base: Int, splitIndex: Int) -> Int {
        guard splitIndex > 0 else { return base }
        let multiplier = 1_000
        if base <= (Int.max - splitIndex) / multiplier {
            return base * multiplier + splitIndex
        }
        return base + splitIndex
    }
}

nonisolated struct WhisperSpeakerID: RawRepresentable, Hashable, Codable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }
}

nonisolated struct WhisperSpeakerRecognitionResult: Equatable, Sendable {
    let speakerID: WhisperSpeakerID
    let confidence: Double?
    let timeRange: RecognitionTimeRange
}

struct WhisperSpeakerRecognitionService {
    func localSpeakerID(forOrdinal ordinal: Int) -> WhisperSpeakerID {
        WhisperSpeakerID(rawValue: "speaker_\(max(1, ordinal))")
    }
}

nonisolated struct WhisperDesktopProfilePackManifest: Equatable, Sendable {
    let schemaVersion: Int
    let sourceVersion: String
    let checksum: String
    let entries: [String]
}

nonisolated struct WhisperDesktopProfileBridgeValidation: Equatable, Sendable {
    let isValid: Bool
    let failures: [String]
}

nonisolated enum WhisperDesktopProfileBridge {
    static func validate(manifest: WhisperDesktopProfilePackManifest) -> WhisperDesktopProfileBridgeValidation {
        var failures: [String] = []
        let normalizedEntries = manifest.entries.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if manifest.schemaVersion <= 0 {
            failures.append("schema_version")
        }
        if manifest.sourceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            failures.append("source_version")
        }
        if !WhisperRecognitionModelManifestEntry.isSHA256(
            manifest.checksum.trimmingCharacters(in: .whitespacesAndNewlines)
        ) {
            failures.append("checksum")
        }
        if !normalizedEntries.contains("manifest.json") {
            failures.append("manifest_entry")
        }
        if !normalizedEntries.contains("WhisperSubtitlePackagingProfile.v1.json") {
            failures.append("profile_entry")
        }
        if normalizedEntries.contains(where: { entry in
            let lowercased = entry.lowercased()
            return lowercased.contains("lora") || lowercased.contains("llm")
        }) {
            failures.append("desktop_runtime_entry")
        }
        return WhisperDesktopProfileBridgeValidation(isValid: failures.isEmpty, failures: failures)
    }
}
