import Foundation

// Thin adapters mapping the app subtitle model into the pure learning core.
public extension TimedText {
    init(segment: SubtitleSegment) {
        self.init(text: segment.text, start: segment.start, end: segment.end)
    }
}

public extension Array where Element == SubtitleSegment {
    /// Non-gap segments as `TimedText` for the learning core.
    var learningTimedTexts: [TimedText] {
        compactMap { $0.isGap ? nil : TimedText(segment: $0) }
    }
}

public extension SubtitleTrainingPairExtractor {
    /// Convenience over the app model: aligns raw STT segments to user target
    /// segments, ignoring gap rows on both sides.
    static func extract(rawSegments: [SubtitleSegment], targetSegments: [SubtitleSegment]) -> [SubtitleTrainingPair] {
        extract(raw: rawSegments.learningTimedTexts, target: targetSegments.learningTimedTexts)
    }
}

public extension LearnedSubtitleStatisticsAggregator {
    static func aggregate(segments: [SubtitleSegment]) -> LearnedSubtitleStatistics {
        aggregate(segments.learningTimedTexts)
    }
}

public extension CustomPolicyTrainer {
    /// Full loop from `(video, subtitle)`-derived segments: extract the user's
    /// target captions, train, and persist. Returns the trained bundle (nil if
    /// ineligible). A not-yet-validated bundle is still persisted so the UI can
    /// show "trained — validating"; the resolver ignores it until `isActive`.
    static func trainAndStoreLora(
        targetSegments: [SubtitleSegment],
        language: String,
        store: CustomSubtitlePolicyStore,
        tuning: SubtitlePackagingPolicyFitter.Tuning = .init()
    ) throws -> CustomSubtitlePolicyBundle? {
        guard let bundle = trainLora(
            from: targetSegments.learningTimedTexts,
            language: language,
            tuning: tuning
        ) else {
            return nil
        }
        try store.store(bundle)
        return bundle
    }
}
