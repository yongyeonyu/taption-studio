import Foundation

public enum SpeechRuntimeModelID: String, CaseIterable, Codable, Hashable, Sendable {
    case appleSpeechTranscriber = "apple_speech_transcriber"
    case smallMultilingual = "small_multilingual"
    case mediumMultilingual = "medium_multilingual"
    case largeMultilingual = "large_multilingual"
    case largeV3TurboSTT2 = "large_v3_turbo_stt2"
}
public enum SpeechRuntimeModelGate: String, Codable, Sendable {
    case systemManaged = "system_managed"
    case firstProof = "first_proof"
    case blockedUntilSmallProof = "blocked_until_small_proof"
    case blockedUntilManifestProof = "blocked_until_manifest_proof"
}

public struct SpeechRuntimeModelDescriptor: Equatable, Codable, Sendable {
    public let id: SpeechRuntimeModelID
    public let displayName: String
    public let family: String
    public let runtimeVariant: String
    public let modelRepository: String
    public let isMultilingual: Bool
    public let gate: SpeechRuntimeModelGate
    public let requiresChecksum: Bool
    public let checksum: String?
    public let checksumAlgorithm: String?
    public let expectedByteCount: Int?
    public let isRuntimeDownloadSupported: Bool
    /// Upstream git revision the download is pinned to. `nil` follows `main`.
    public let revision: String?

    public init(
        id: SpeechRuntimeModelID,
        displayName: String,
        family: String,
        runtimeVariant: String,
        modelRepository: String,
        isMultilingual: Bool,
        gate: SpeechRuntimeModelGate,
        requiresChecksum: Bool,
        checksum: String?,
        checksumAlgorithm: String?,
        expectedByteCount: Int?,
        isRuntimeDownloadSupported: Bool,
        revision: String? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.family = family
        self.runtimeVariant = runtimeVariant
        self.modelRepository = modelRepository
        self.isMultilingual = isMultilingual
        self.gate = gate
        self.requiresChecksum = requiresChecksum
        self.checksum = checksum
        self.checksumAlgorithm = checksumAlgorithm
        self.expectedByteCount = expectedByteCount
        self.isRuntimeDownloadSupported = isRuntimeDownloadSupported
        self.revision = revision
    }
}

public enum SpeechRuntimeModelCatalog {
    public static let checksumAlgorithm = "sha256-directory-v1"

    public static let descriptors: [SpeechRuntimeModelDescriptor] = [
        SpeechRuntimeModelDescriptor(
            id: .appleSpeechTranscriber,
            displayName: "Apple SpeechTranscriber",
            family: "Apple Speech",
            runtimeVariant: "apple_speechtranscriber_ios26",
            modelRepository: "system",
            isMultilingual: true,
            gate: .systemManaged,
            requiresChecksum: false,
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isRuntimeDownloadSupported: false
        ),
        SpeechRuntimeModelDescriptor(
            id: .smallMultilingual,
            displayName: "Small Multilingual",
            family: "Whisper",
            runtimeVariant: "openai_whisper-small",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .firstProof,
            requiresChecksum: true,
            checksum: "63f6b65d0a9d6076b94057f57a8bead59139b59411dc9df60d9a9a5080ff96eb",
            checksumAlgorithm: checksumAlgorithm,
            expectedByteCount: 486_487_465,
            isRuntimeDownloadSupported: true,
            // argmaxinc/whisperkit-coreml 2026-08-19. This revision's
            // openai_whisper-small reproduces sha256-directory-v1
            // 63f6b65d0a9d6076b94057f57a8bead59139b59411dc9df60d9a9a5080ff96eb
            // (486,487,465 bytes), the digest of the device install.
            revision: "0f63a7800b00dd0226abd051b906c246e1907482"
        ),
        SpeechRuntimeModelDescriptor(
            id: .mediumMultilingual,
            displayName: "Medium Multilingual",
            family: "Whisper",
            runtimeVariant: "openai_whisper-medium",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .blockedUntilManifestProof,
            requiresChecksum: true,
            checksum: "63ada5372665eb271989af35fab8399503fb3487640f6c9aaf3e95b53ffe6aae",
            checksumAlgorithm: checksumAlgorithm,
            expectedByteCount: 1_529_654_233,
            isRuntimeDownloadSupported: true
        ),
        SpeechRuntimeModelDescriptor(
            id: .largeMultilingual,
            displayName: "Large Multilingual",
            family: "Whisper",
            runtimeVariant: "openai_whisper-large-v3-v20240930_626MB",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .blockedUntilSmallProof,
            requiresChecksum: true,
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isRuntimeDownloadSupported: true
        ),
        SpeechRuntimeModelDescriptor(
            id: .largeV3TurboSTT2,
            displayName: "Large V3 Turbo",
            family: "Whisper",
            runtimeVariant: "openai_whisper-large-v3-v20240930_turbo_632MB",
            modelRepository: "argmaxinc/whisperkit-coreml",
            isMultilingual: true,
            gate: .blockedUntilSmallProof,
            requiresChecksum: true,
            checksum: nil,
            checksumAlgorithm: nil,
            expectedByteCount: nil,
            isRuntimeDownloadSupported: true
        )
    ]

    public static func descriptor(for id: SpeechRuntimeModelID) -> SpeechRuntimeModelDescriptor? {
        descriptors.first { $0.id == id }
    }
}
