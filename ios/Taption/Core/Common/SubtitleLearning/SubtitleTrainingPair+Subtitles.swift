import Foundation
import TaptionSubtitleLearningKit

// Thin adapters mapping the app subtitle model into the pure learning core.
extension TimedText {
    init(segment: SubtitleSegment) {
        self.init(text: segment.text, start: segment.start, end: segment.end)
    }
}

extension Array where Element == SubtitleSegment {
    /// Non-gap segments as `TimedText` for the learning core.
    var learningTimedTexts: [TimedText] {
        compactMap { $0.isGap ? nil : TimedText(segment: $0) }
    }
}

extension SubtitleTrainingPairExtractor {
    /// Convenience over the app model: aligns raw STT segments to user target
    /// segments, ignoring gap rows on both sides.
    static func extract(rawSegments: [SubtitleSegment], targetSegments: [SubtitleSegment]) -> [SubtitleTrainingPair] {
        extract(raw: rawSegments.learningTimedTexts, target: targetSegments.learningTimedTexts)
    }
}

extension LearnedSubtitleStatisticsAggregator {
    static func aggregate(segments: [SubtitleSegment]) -> LearnedSubtitleStatistics {
        aggregate(segments.learningTimedTexts)
    }
}
