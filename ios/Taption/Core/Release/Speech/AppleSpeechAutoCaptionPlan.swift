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
    /// Owner 2026-11-30 20:02: Deepgram is a selectable Auto Caption engine
    /// next to the Apple/Whisper routes. It produces the same chunk shape so
    /// the existing caption mapper and editable track stay one path; the name
    /// of this enum is historical and now means "speech auto-caption backend".
    case deepgramExternal
    case unsupported
    /// Chunks from the opt-in cloud engine (FNR1207A01). They ride the same
    /// chunk-to-subtitle path as the Apple engine.
    case cartesiaInk
    /// Chunks from the second opt-in cloud provider (ELB1209A01).
    case elevenLabsScribe
    /// Chunks from the optional on-device Cohere engine (CTR1208A03). No word
    /// timestamps; same chunk-to-subtitle path as the Apple engine.
    case cohereTranscribe

    var sourceLabel: String {
        switch self {
        case .cohereTranscribe:
            return "Cohere Transcribe"
        case .cartesiaInk:
            return "Cartesia Ink"
        case .elevenLabsScribe:
            return "ElevenLabs Scribe"
        case .speechTranscriber:
            return "Apple Speech"
        case .dictationTranscriber:
            return "Apple Dictation"
        case .sfSpeechRecognizerOnDevice:
            return "Apple Speech Legacy"
        case .sfSpeechRecognizerServer:
            return "Apple Speech Server"
        case .deepgramExternal:
            return "Deepgram"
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
    /// Raw mapping only: Apple chunk -> `SubtitleSegment`, no S2/S3 stage.
    /// Kept as its own entry point so the mapping itself stays provable
    /// independently of the post-processing policy.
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

    /// The engine-common publish path for the Apple engine.
    ///
    /// Runs exactly the same S3 (split / merge / CPS / duration) and S2
    /// (word-boundary, VAD-edge, frame quantization) stage the Whisper engine
    /// runs, by routing Apple chunks through the one implementation in
    /// `WhisperSubtitlePackagingPolicy` instead of re-deriving those rules here.
    /// Chunks are grouped by their `source` label so a merge can never join two
    /// different backends or locales, and the label is restored afterwards.
    ///
    /// Inputs Apple does not provide are simply absent, and the stage degrades
    /// cleanly: no decoder word timings (segment edges are used as-is), no VAD
    /// ranges unless the caller supplies them, and no frame quantization unless
    /// the caller supplies the timeline FPS.
    static func refinedSubtitleSegments(
        from chunks: [AppleSpeechTranscriptionChunk],
        minimumDuration: TimeInterval = 0.1,
        finalResultsOnly: Bool = true,
        policy: SubtitleTimingPolicy = SubtitleTimingPolicyGate.production,
        speechRanges: [RecognitionTimeRange] = [],
        framesPerSecond: Double? = nil,
        jobID: UUID = UUID(),
        usesLanguagePackagingPolicy: Bool = true,
        usesLearnedDLTiming _: Bool = true,
        usesWordVADRefinement: Bool = true,
        packagesWhenTimingPolicyDisabled: Bool = false,
        recordsProbe: Bool = true
    ) -> [SubtitleSegment] {
        let mapped = subtitleSegments(
            from: chunks,
            minimumDuration: minimumDuration,
            finalResultsOnly: finalResultsOnly
        )
        guard !mapped.isEmpty else { return mapped }
        let timingPolicy = usesWordVADRefinement ? policy : .disabled
        guard timingPolicy.isActive || packagesWhenTimingPolicyDisabled else {
            return mapped
        }

        var windowIDsBySource: [String: UUID] = [:]
        var sourcesByWindowID: [UUID: String] = [:]
        var packets: [RecognitionDraftSubtitlePacket] = []
        packets.reserveCapacity(mapped.count)
        for (offset, segment) in mapped.enumerated() {
            let sourceKey = segment.source ?? ""
            let windowID = windowIDsBySource[sourceKey] ?? {
                let fresh = UUID()
                windowIDsBySource[sourceKey] = fresh
                sourcesByWindowID[fresh] = sourceKey
                return fresh
            }()
            packets.append(
                RecognitionDraftSubtitlePacket(
                    id: segment.id,
                    jobID: jobID,
                    windowID: windowID,
                    start: segment.start,
                    end: segment.end,
                    text: segment.text,
                    speakerID: segment.speaker,
                    confidence: nil,
                    isStable: true,
                    sequence: offset + 1
                )
            )
        }

        let languageTag = dominantLocaleIdentifier(in: chunks)
        let timing = SubtitleTimingRefinementContext(
            policy: timingPolicy,
            languageTag: languageTag,
            // The shared final publish pipeline applies the learned DL payload
            // once, after this single language-packaging pass.
            dlTimingProfile: nil,
            speechEdges: SubtitleSpeechEdgeTable(speechRanges: speechRanges),
            framesPerSecond: framesPerSecond,
            jobID: jobID,
            windowRange: RecognitionTimeRange(
                start: mapped.first?.start ?? 0,
                end: mapped.map(\.end).max() ?? 0
            ),
            wordTimestampsSupported: false
        )
        let packaged = WhisperSubtitlePackagingPolicy.packagedDrafts(
            from: packets,
            profile: WhisperSubtitlePackagingProfile.autoCaptionProfile(
                forLanguageTag: languageTag,
                usesLoRA: usesLanguagePackagingPolicy
            ),
            extendsForReadability: false,
            bridgesShortGapsBeforeFinalization: false,
            timing: timing
        )
        if recordsProbe {
            SubtitleTimingPolicyProbe.record(metrics: packaged.metrics, context: timing)
        }
        return packaged.packets.enumerated().map { offset, packet in
            SubtitleSegment(
                id: packet.id,
                index: offset + 1,
                start: packet.start,
                end: packet.end,
                text: packet.text,
                speaker: packet.speakerID,
                isGap: false,
                source: packet.windowID.flatMap { sourcesByWindowID[$0] }
            )
        }
    }

    /// Maps the system-managed engine's post-pass result into the common STT2
    /// candidate shape. Timing still passes through the shared subtitle
    /// packaging policy, while confidence is restored from the overlapping
    /// Apple chunks so the selective assembly can make the same evidence-based
    /// replacement decision it makes for a Whisper candidate.
    static func stt2DraftRows(
        from chunks: [AppleSpeechTranscriptionChunk],
        minimumDuration: TimeInterval = 0.1,
        speechRanges: [RecognitionTimeRange] = [],
        framesPerSecond: Double? = nil,
        jobID: UUID = UUID(),
        usesLanguagePackagingPolicy: Bool = true,
        usesLearnedDLTiming: Bool = true,
        usesWordVADRefinement: Bool = true
    ) -> [WhisperRecognitionDraftRow] {
        let segments = refinedSubtitleSegments(
            from: chunks,
            minimumDuration: minimumDuration,
            speechRanges: speechRanges,
            framesPerSecond: framesPerSecond,
            jobID: jobID,
            usesLanguagePackagingPolicy: usesLanguagePackagingPolicy,
            usesLearnedDLTiming: usesLearnedDLTiming,
            usesWordVADRefinement: usesWordVADRefinement,
            packagesWhenTimingPolicyDisabled: true,
            recordsProbe: false
        )
        return segments.map { segment in
            WhisperRecognitionDraftRow(
                id: segment.id,
                start: segment.start,
                end: segment.end,
                text: segment.text,
                speakerID: segment.speaker,
                confidence: overlappingConfidence(for: segment, in: chunks),
                state: .stableDraft,
                sourceWindowID: jobID
            )
        }
    }

    /// The locale that produced most of the transcript, used to pick the
    /// packaging profile and the NaturalLanguage language. Ties resolve on the
    /// identifier so the choice is deterministic.
    static func dominantLocaleIdentifier(
        in chunks: [AppleSpeechTranscriptionChunk]
    ) -> String? {
        var counts: [String: Int] = [:]
        for chunk in chunks {
            guard let identifier = chunk.localeIdentifier?
                .trimmingCharacters(in: .whitespacesAndNewlines),
                !identifier.isEmpty else { continue }
            counts[identifier, default: 0] += 1
        }
        return counts
            .sorted { lhs, rhs in
                lhs.value == rhs.value ? lhs.key < rhs.key : lhs.value > rhs.value
            }
            .first?
            .key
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

    private static func overlappingConfidence(
        for segment: SubtitleSegment,
        in chunks: [AppleSpeechTranscriptionChunk]
    ) -> Double? {
        var weightedTotal: Double = 0
        var totalWeight: Double = 0
        for chunk in chunks {
            guard chunk.isFinal,
                  let confidence = chunk.confidence,
                  confidence.isFinite else { continue }
            let overlap = max(
                0,
                min(segment.end, chunk.endTime) - max(segment.start, chunk.startTime)
            )
            guard overlap > 0 else { continue }
            weightedTotal += min(1, max(0, confidence)) * overlap
            totalWeight += overlap
        }
        guard totalWeight > 0 else { return nil }
        return weightedTotal / totalWeight
    }
}
