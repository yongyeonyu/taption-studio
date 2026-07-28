import Foundation
#if canImport(AVFoundation)
import AVFoundation
#endif
#if canImport(Speech)
import Speech
#endif

nonisolated enum AppleSpeechAutoCaptionBackend: String, Codable, Equatable, Sendable {
    case speechTranscriber
    case dictationTranscriber
    case sfSpeechRecognizerOnDevice
    case sfSpeechRecognizerServer
    case unsupported

    var sourceLabel: String {
        switch self {
        case .speechTranscriber:
            return "Apple Speech"
        case .dictationTranscriber:
            return "Apple Dictation"
        case .sfSpeechRecognizerOnDevice:
            return "Apple Speech Legacy"
        case .sfSpeechRecognizerServer:
            return "Apple Speech Server"
        case .unsupported:
            return "Unsupported Speech Backend"
        }
    }
}

nonisolated enum AppleSpeechTranscriberModelAvailabilityStatus: String, Equatable, Sendable {
    case available
    case requiresIOS26 = "requires_ios_26"
    case frameworkUnavailable = "framework_unavailable"

    var isEnabled: Bool {
        self == .available
    }
}

nonisolated enum AppleSpeechTranscriberModelAvailability {
    static func status(
        osMajorVersion: Int,
        frameworkAvailable: Bool
    ) -> AppleSpeechTranscriberModelAvailabilityStatus {
        guard osMajorVersion >= 26 else {
            return .requiresIOS26
        }
        return frameworkAvailable ? .available : .frameworkUnavailable
    }

    static var currentStatus: AppleSpeechTranscriberModelAvailabilityStatus {
        let osMajorVersion = ProcessInfo.processInfo.operatingSystemVersion.majorVersion
        guard osMajorVersion >= 26 else {
            return .requiresIOS26
        }
        #if canImport(Speech)
        if #available(iOS 26.0, *) {
            return status(
                osMajorVersion: osMajorVersion,
                frameworkAvailable: SpeechTranscriber.isAvailable
            )
        }
        #endif
        return .frameworkUnavailable
    }

    static var isEnabledOnCurrentDevice: Bool {
        currentStatus.isEnabled
    }
}

struct AppleSpeechAutoCaptionCapabilitySnapshot: Equatable, Sendable {
    let osMajorVersion: Int
    let speechTranscriberSupported: Bool
    let dictationTranscriberSupported: Bool
    let sfSpeechRecognizerAvailable: Bool
    let sfSpeechRecognizerSupportsOnDevice: Bool
    let userAllowsNetworkRecognition: Bool

    init(
        osMajorVersion: Int,
        speechTranscriberSupported: Bool,
        dictationTranscriberSupported: Bool,
        sfSpeechRecognizerAvailable: Bool,
        sfSpeechRecognizerSupportsOnDevice: Bool,
        userAllowsNetworkRecognition: Bool = false
    ) {
        self.osMajorVersion = osMajorVersion
        self.speechTranscriberSupported = speechTranscriberSupported
        self.dictationTranscriberSupported = dictationTranscriberSupported
        self.sfSpeechRecognizerAvailable = sfSpeechRecognizerAvailable
        self.sfSpeechRecognizerSupportsOnDevice = sfSpeechRecognizerSupportsOnDevice
        self.userAllowsNetworkRecognition = userAllowsNetworkRecognition
    }
}

struct AppleSpeechAutoCaptionPlan: Equatable, Sendable {
    let backend: AppleSpeechAutoCaptionBackend
    let keepsAudioOnDevice: Bool
    let requiresAssetInstallation: Bool
    let requiresSpeechRecognitionPermission: Bool
    let mayUseNetwork: Bool
    let summary: String
    let fallbackReason: String?
}

enum AppleSpeechAutoCaptionPlanner {
    static func plan(for capability: AppleSpeechAutoCaptionCapabilitySnapshot) -> AppleSpeechAutoCaptionPlan {
        if capability.osMajorVersion >= 26 {
            if capability.speechTranscriberSupported {
                return AppleSpeechAutoCaptionPlan(
                    backend: .speechTranscriber,
                    keepsAudioOnDevice: true,
                    requiresAssetInstallation: true,
                    requiresSpeechRecognitionPermission: true,
                    mayUseNetwork: false,
                    summary: "Use SpeechTranscriber with downloaded on-device Apple Speech assets.",
                    fallbackReason: nil
                )
            }

            if capability.dictationTranscriberSupported {
                return AppleSpeechAutoCaptionPlan(
                    backend: .dictationTranscriber,
                    keepsAudioOnDevice: true,
                    requiresAssetInstallation: true,
                    requiresSpeechRecognitionPermission: true,
                    mayUseNetwork: false,
                    summary: "Fallback to DictationTranscriber when SpeechTranscriber support is missing for the locale or device.",
                    fallbackReason: "SpeechTranscriber support unavailable."
                )
            }
        }

        if capability.sfSpeechRecognizerAvailable {
            if capability.sfSpeechRecognizerSupportsOnDevice {
                return AppleSpeechAutoCaptionPlan(
                    backend: .sfSpeechRecognizerOnDevice,
                    keepsAudioOnDevice: true,
                    requiresAssetInstallation: false,
                    requiresSpeechRecognitionPermission: true,
                    mayUseNetwork: false,
                    summary: "Use legacy SFSpeechRecognizer in on-device mode on iOS/iPadOS 18-25 or when newer SpeechAnalyzer modules are unavailable.",
                    fallbackReason: capability.osMajorVersion >= 26
                        ? "SpeechAnalyzer modules unavailable for this locale or device."
                        : "Running on pre-iOS 26 Speech framework."
                )
            }

            if capability.userAllowsNetworkRecognition {
                return AppleSpeechAutoCaptionPlan(
                    backend: .sfSpeechRecognizerServer,
                    keepsAudioOnDevice: false,
                    requiresAssetInstallation: false,
                    requiresSpeechRecognitionPermission: true,
                    mayUseNetwork: true,
                    summary: "Use server-backed SFSpeechRecognizer only after explicit owner approval and privacy disclosure updates.",
                    fallbackReason: "On-device speech recognition unavailable for this locale."
                )
            }

            return AppleSpeechAutoCaptionPlan(
                backend: .unsupported,
                keepsAudioOnDevice: false,
                requiresAssetInstallation: false,
                requiresSpeechRecognitionPermission: true,
                mayUseNetwork: false,
                summary: "Stop before transcription because the remaining SFSpeechRecognizer path would require network recognition.",
                fallbackReason: "On-device speech recognition unavailable and network fallback not allowed."
            )
        }

        return AppleSpeechAutoCaptionPlan(
            backend: .unsupported,
            keepsAudioOnDevice: false,
            requiresAssetInstallation: false,
            requiresSpeechRecognitionPermission: false,
            mayUseNetwork: false,
            summary: "Speech auto-caption is unavailable on this OS or device until a supported Apple Speech backend exists.",
            fallbackReason: "No Apple Speech backend available."
        )
    }
}

nonisolated struct AppleSpeechTranscriptionChunk: Equatable, Sendable {
    let startTime: TimeInterval
    let endTime: TimeInterval
    let text: String
    let isFinal: Bool
    let confidence: Double?
    let speaker: String?
    let backend: AppleSpeechAutoCaptionBackend
    let localeIdentifier: String?

    init(
        startTime: TimeInterval,
        endTime: TimeInterval,
        text: String,
        isFinal: Bool = true,
        confidence: Double? = nil,
        speaker: String? = nil,
        backend: AppleSpeechAutoCaptionBackend,
        localeIdentifier: String? = nil
    ) {
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.isFinal = isFinal
        self.confidence = confidence
        self.speaker = speaker
        self.backend = backend
        self.localeIdentifier = localeIdentifier
    }
}

enum SpeechPermissionService {
    private static let cache = PermissionCache()

    static func requestSpeechRecognitionPermission() async -> Bool {
        await cache.requestSpeechRecognitionPermission()
    }

    static func requestMicrophonePermission() async -> Bool {
        await cache.requestMicrophonePermission()
    }

    #if DEBUG
    static func resetPermissionCaches() {
        Task { @MainActor in
            await cache.reset()
        }
    }
    #endif

    private actor PermissionCache {
        #if canImport(Speech)
        private var speechAuthorizationStatus: SFSpeechRecognizerAuthorizationStatus?
        #endif
        private var microphonePermissionGranted: Bool? = nil

        func requestSpeechRecognitionPermission() async -> Bool {
            #if canImport(Speech)
            if let cached = speechAuthorizationStatus,
               cached != .notDetermined {
                return cached == .authorized
            }

            let currentStatus = SFSpeechRecognizer.authorizationStatus()
            if currentStatus != .notDetermined {
                speechAuthorizationStatus = currentStatus
                return currentStatus == .authorized
            }

            let status = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { authorizationStatus in
                    continuation.resume(returning: authorizationStatus)
                }
            }
            speechAuthorizationStatus = status
            return status == .authorized
            #else
            return false
            #endif
        }

        func requestMicrophonePermission() async -> Bool {
            #if canImport(AVFoundation)
            if let cached = microphonePermissionGranted {
                return cached
            }

            if let current = currentMicrophonePermission() {
                microphonePermissionGranted = current
                return current
            }

            // Taption's public target is iOS/iPadOS 18+, so keep microphone permission on AVAudioApplication.
            let permission = await withCheckedContinuation { continuation in
                AVAudioApplication.requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
            microphonePermissionGranted = permission
            return permission
            #else
            return false
            #endif
        }

        #if canImport(AVFoundation)
        private func currentMicrophonePermission() -> Bool? {
            switch AVAudioApplication.shared.recordPermission {
            case .granted:
                return true
            case .denied:
                return false
            case .undetermined:
                return nil
            @unknown default:
                return nil
            }
        }
        #endif

        func reset() {
            #if canImport(Speech)
            speechAuthorizationStatus = nil
            #endif
            microphonePermissionGranted = nil
        }
    }
}

enum SpeechAutoCaptionSegmentMapper {
    static func subtitleSegments(
        from chunks: [AppleSpeechTranscriptionChunk],
        minimumDuration: TimeInterval = 0.1,
        finalResultsOnly: Bool = true
    ) -> [SubtitleSegment] {
        let normalized = chunks
            .filter { chunk in
                !finalResultsOnly || chunk.isFinal
            }
            .compactMap { chunk -> (start: TimeInterval, end: TimeInterval, text: String, speaker: String?, source: String)? in
                let normalizedText = normalizedText(chunk.text)
                guard !normalizedText.isEmpty else { return nil }
                let start = max(0, chunk.startTime.isFinite ? chunk.startTime : 0)
                let safeMinimumDuration = max(0.1, minimumDuration)
                let proposedEnd = chunk.endTime.isFinite ? chunk.endTime : start
                let end = max(start + safeMinimumDuration, proposedEnd)
                return (
                    start: start,
                    end: end,
                    text: normalizedText,
                    speaker: normalizedSpeaker(chunk.speaker),
                    source: sourceLabel(for: chunk)
                )
            }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.text < rhs.text
            }

        return normalized.enumerated().map { offset, chunk in
            SubtitleSegment(
                index: offset + 1,
                start: chunk.start,
                end: chunk.end,
                text: chunk.text,
                speaker: chunk.speaker,
                isGap: false,
                source: chunk.source
            )
        }
    }

    static func sourceLabel(for chunk: AppleSpeechTranscriptionChunk) -> String {
        sourceLabel(for: chunk.backend, localeIdentifier: chunk.localeIdentifier)
    }

    static func sourceLabel(
        for backend: AppleSpeechAutoCaptionBackend,
        localeIdentifier: String?
    ) -> String {
        guard let localeIdentifier = localeIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
              !localeIdentifier.isEmpty else {
            return backend.sourceLabel
        }
        return "\(backend.sourceLabel) (\(localeIdentifier))"
    }

    private static func normalizedText(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func normalizedSpeaker(_ speaker: String?) -> String? {
        guard let speaker else { return nil }
        let trimmed = speaker.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
