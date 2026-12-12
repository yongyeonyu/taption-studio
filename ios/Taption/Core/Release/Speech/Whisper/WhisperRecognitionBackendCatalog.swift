@preconcurrency import AVFoundation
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
    /// Cloud batch recognition with the user's own key (FNR1207A01, owner
    /// 2026-12-08: beta, opt-in). Never the default engine.
    case cartesiaInk = "cartesia_ink"
    /// Second cloud provider with the user's own key (ELB1209A01). Never the
    /// default engine.
    case elevenLabsScribe = "elevenlabs_scribe"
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
    /// The engine runs on a server: recognition needs the network and sends
    /// the extracted audio. Usable only after the user picks it, enters a key
    /// and confirms the transfer.
    case networkRuntimeRequired = "network_runtime_required"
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
        ),
        WhisperRecognitionBackendDescriptor(
            id: .cartesiaInk,
            displayName: "Cartesia Ink",
            acceleration: .vendorSDK,
            networkPolicy: .networkRuntimeRequired,
            supportsTimestamps: true,
            supportsStreaming: false,
            isPrimaryV1Candidate: false,
            releaseGate: "user_key_consent_and_owner_approved_live_call"
        ),
        WhisperRecognitionBackendDescriptor(
            id: .elevenLabsScribe,
            displayName: "ElevenLabs Scribe",
            acceleration: .vendorSDK,
            networkPolicy: .networkRuntimeRequired,
            supportsTimestamps: true,
            supportsStreaming: false,
            isPrimaryV1Candidate: false,
            releaseGate: "user_key_consent_and_owner_approved_live_call"
        )
    ]

    static var primary: WhisperRecognitionBackendDescriptor {
        if let descriptor = descriptor(for: primaryBackendID) { return descriptor }
        return v1RuntimeCandidates.first ?? Self.driftFallbackDescriptor
    }

    /// Returned only when `primaryBackendID` is missing from `descriptors`.
    ///
    /// The previous implementation force-unwrapped the lookup, so a catalog
    /// that drifts away from `primaryBackendID` trapped every `.primary` caller
    /// at once. Degrading to an inert descriptor keeps the settings UI alive
    /// and makes the drift visible through `releaseGate` instead.
    private static let driftFallbackDescriptor = WhisperRecognitionBackendDescriptor(
        id: .whisperKit,
        displayName: "Unknown",
        acceleration: .unknown,
        networkPolicy: .notAllowedForV1,
        supportsTimestamps: false,
        supportsStreaming: false,
        isPrimaryV1Candidate: false,
        releaseGate: "primary_backend_missing_from_catalog"
    )

    static func descriptor(for id: WhisperRecognitionBackendID) -> WhisperRecognitionBackendDescriptor? {
        descriptors.first { $0.id == id }
    }

    /// On-device candidates. A cloud engine is never one of them: it is
    /// reached only through `cloudOptInBackends`.
    static var v1RuntimeCandidates: [WhisperRecognitionBackendDescriptor] {
        descriptors.filter {
            $0.networkPolicy != .notAllowedForV1 && $0.networkPolicy != .networkRuntimeRequired
        }
    }

    /// Engines that send audio to a server. Opt-in only.
    static var cloudOptInBackends: [WhisperRecognitionBackendDescriptor] {
        descriptors.filter { $0.networkPolicy == .networkRuntimeRequired }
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
    case requiresUserKeyAndConsent = "requires_user_key_and_consent"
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
        case .cartesiaInk:
            return blockedReport(
                descriptor,
                sourceReference: "Cartesia batch speech-to-text, model ink-whisper",
                licenseStatus: "vendor_terms_user_key_no_sdk",
                minimumOSStatus: "network_required_no_sdk",
                supportStatus: "word_timestamps_documented_live_call_not_run",
                modelSizeStorageStatus: "no_on_device_model",
                readiness: .requiresUserKeyAndConsent,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Cloud opt-in with the user's key; sends extracted audio after consent. Live call needs owner approval."
            )
        case .elevenLabsScribe:
            return blockedReport(
                descriptor,
                sourceReference: "ElevenLabs batch speech-to-text, model scribe_v3",
                licenseStatus: "vendor_terms_user_key_no_sdk",
                minimumOSStatus: "network_required_no_sdk",
                supportStatus: "word_timestamps_documented_live_call_not_run",
                modelSizeStorageStatus: "no_on_device_model",
                readiness: .requiresUserKeyAndConsent,
                sameClipProofPath: sameClipProofPath,
                baselineProofRunID: baselineProofRunID,
                blockerSummary: "Cloud opt-in with the user's key; sends extracted audio after consent. Live call needs owner approval."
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
