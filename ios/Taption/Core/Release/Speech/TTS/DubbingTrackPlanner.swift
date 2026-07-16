import Foundation

/// One unit of speech to synthesize for a subtitle row. Pure data — the builder
/// turns these into audio. `spokenText` may differ from the subtitle's display
/// text (N4 translation, N10 respelling applied downstream).
public nonisolated struct TTSSynthesisJob: Equatable, Sendable, Identifiable {
    public var id: UUID { segmentID }
    public let segmentID: UUID
    public let index: Int
    public let start: TimeInterval
    /// The subtitle's on-screen duration this speech should try to fit (N8).
    public let targetDuration: TimeInterval
    public let spokenText: String
    public let speaker: String?
    public let voiceID: String?
    public let languageBCP47: String?

    public init(
        segmentID: UUID,
        index: Int,
        start: TimeInterval,
        targetDuration: TimeInterval,
        spokenText: String,
        speaker: String?,
        voiceID: String?,
        languageBCP47: String?
    ) {
        self.segmentID = segmentID
        self.index = index
        self.start = start
        self.targetDuration = targetDuration
        self.spokenText = spokenText
        self.speaker = speaker
        self.voiceID = voiceID
        self.languageBCP47 = languageBCP47
    }
}

/// N3/N4/N6/N7 — builds the ordered list of synthesis jobs for a dub track from a
/// subtitle track. Pure and deterministic; the async `DubbingTrackBuilder`
/// consumes the jobs. Coverage selects which rows to synthesize; the speaker
/// voice map (N7) picks the voice; per-segment `translations` (N4) override the
/// spoken text for foreign-language voiceover.
public nonisolated enum DubbingTrackPlanner {
    public enum Coverage: Equatable, Sendable {
        /// N3 — only rows that have text but are not yet recorded by the user.
        case fillGaps(recordedSegmentIDs: Set<UUID>)
        /// N6 — every row (a fully synthesized track).
        case full
    }

    public static func jobs(
        segments: [SubtitleSegment],
        coverage: Coverage,
        voiceMap: SpeakerVoiceMap,
        defaultVoiceID: String?,
        languageBCP47: String?,
        translations: [UUID: String] = [:]
    ) -> [TTSSynthesisJob] {
        segments.compactMap { segment in
            // Never synthesize gap spacers.
            guard !segment.isGap else { return nil }

            let spoken = (translations[segment.id] ?? segment.text)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !spoken.isEmpty else { return nil }

            switch coverage {
            case .fillGaps(let recorded):
                guard !recorded.contains(segment.id) else { return nil }
            case .full:
                break
            }

            let voiceID = voiceMap.voiceID(for: segment.speaker) ?? defaultVoiceID
            return TTSSynthesisJob(
                segmentID: segment.id,
                index: segment.index,
                start: segment.start,
                targetDuration: max(0, segment.end - segment.start),
                spokenText: spoken,
                speaker: segment.speaker,
                voiceID: voiceID,
                languageBCP47: languageBCP47
            )
        }
    }
}
