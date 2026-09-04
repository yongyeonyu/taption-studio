import Foundation

/// A minimal timed text span, decoupled from `SubtitleSegment` so the learning
/// core is pure Foundation and fully unit-testable. Adapters map the app model
/// to this in `SubtitleTrainingPair+Subtitles`.
public nonisolated struct TimedText: Equatable, Sendable {
    public let text: String
    public let start: TimeInterval
    public let end: TimeInterval

    public init(text: String, start: TimeInterval, end: TimeInterval) {
        self.text = text
        self.start = start
        self.end = end
    }

    public var duration: TimeInterval { max(0, end - start) }
}

/// One aligned `(STT heard → user wrote)` training pair over a target caption's
/// time span. The signal for learning the user's segmentation/correction style.
public nonisolated struct SubtitleTrainingPair: Equatable, Sendable {
    public let rawText: String
    public let targetText: String
    public let targetStart: TimeInterval
    public let targetEnd: TimeInterval

    public init(
        rawText: String,
        targetText: String,
        targetStart: TimeInterval,
        targetEnd: TimeInterval
    ) {
        self.rawText = rawText
        self.targetText = targetText
        self.targetStart = targetStart
        self.targetEnd = targetEnd
    }
}

/// Aligns the user's target captions to the raw STT output by time overlap and
/// produces training pairs. Pure and deterministic.
public nonisolated enum SubtitleTrainingPairExtractor {
    /// A raw span overlaps a target span when their time ranges intersect.
    static func overlaps(_ raw: TimedText, _ target: TimedText) -> Bool {
        raw.start < target.end && raw.end > target.start
    }

    /// For each target span, concatenates (in time order) the text of every raw
    /// span that overlaps it. `raw` is assumed time-ordered; `target` order is
    /// preserved in the output.
    public static func extract(raw: [TimedText], target: [TimedText]) -> [SubtitleTrainingPair] {
        let orderedRaw = raw.sorted { $0.start < $1.start }
        return target.map { targetSpan in
            let heard = orderedRaw
                .filter { overlaps($0, targetSpan) }
                .map(\.text)
                .joined(separator: " ")
                .trimmingCharacters(in: .whitespaces)
            return SubtitleTrainingPair(
                rawText: heard,
                targetText: targetSpan.text,
                targetStart: targetSpan.start,
                targetEnd: targetSpan.end
            )
        }
    }
}
