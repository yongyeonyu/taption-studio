import TaptionSubtitleLearningKit
import Testing
@testable import Taption

struct SubtitleLearningExtractionTests {
    @Test func extractAlignsByTimeOverlapAndConcatenatesRaw() {
        let raw = [
            TimedText(text: "hello there", start: 0.0, end: 2.0),
            TimedText(text: "general", start: 2.0, end: 3.0),
            TimedText(text: "kenobi", start: 3.0, end: 4.0)
        ]
        let target = [
            TimedText(text: "Hello there.", start: 0.0, end: 2.0),
            TimedText(text: "General Kenobi!", start: 2.0, end: 4.0)
        ]
        let pairs = SubtitleTrainingPairExtractor.extract(raw: raw, target: target)
        #expect(pairs.count == 2)
        #expect(pairs[0].rawText == "hello there")
        #expect(pairs[0].targetText == "Hello there.")
        #expect(pairs[1].rawText == "general kenobi")   // both overlapping raw spans, joined
        #expect(pairs[1].targetText == "General Kenobi!")
    }

    @Test func extractIgnoresNonOverlappingRaw() {
        let raw = [TimedText(text: "far away", start: 10.0, end: 11.0)]
        let target = [TimedText(text: "here", start: 0.0, end: 1.0)]
        let pairs = SubtitleTrainingPairExtractor.extract(raw: raw, target: target)
        #expect(pairs[0].rawText == "")
        #expect(pairs[0].targetText == "here")
    }

    @Test func aggregateComputesPackagingStatistics() {
        let targets = [
            TimedText(text: "가나다라마", start: 0.0, end: 1.0),         // 5 compact chars, 5 cps
            TimedText(text: "가나 다라", start: 1.0, end: 3.0),          // 4 compact chars, 2 cps
            TimedText(text: "가나다라마바사", start: 3.0, end: 6.0),      // 7 compact chars
            TimedText(text: "   ", start: 6.0, end: 7.0)                 // blank -> excluded
        ]
        let stats = LearnedSubtitleStatisticsAggregator.aggregate(targets)
        #expect(stats.sampleCount == 3)
        #expect(stats.compactCharsMin == 4)
        #expect(stats.compactCharsMedian == 5)
        #expect(stats.compactCharsMax == 7)
        #expect(stats.durationMedianSec == 2.0)
        #expect(stats.cpsMax == 5.0)
        #expect(stats.medianLineCount == 1)
    }

    @Test func aggregateEmptyIsEmpty() {
        #expect(LearnedSubtitleStatisticsAggregator.aggregate([]) == .empty)
    }

    @Test func compactCharCountExcludesWhitespaceAndCountsLines() {
        #expect(LearnedSubtitleStatisticsAggregator.compactCharCount("a b\tc\n") == 3)
        #expect(LearnedSubtitleStatisticsAggregator.lineCount("one\ntwo") == 2)
        #expect(LearnedSubtitleStatisticsAggregator.lineCount("one") == 1)
    }

    @Test func subtitleAdapterExcludesGaps() {
        let segments = [
            SubtitleSegment(index: 1, start: 0, end: 1, text: "a"),
            SubtitleSegment(index: 2, start: 1, end: 2, text: "", isGap: true),
            SubtitleSegment(index: 3, start: 2, end: 3, text: "b")
        ]
        #expect(segments.learningTimedTexts.map(\.text) == ["a", "b"])
        #expect(LearnedSubtitleStatisticsAggregator.aggregate(segments: segments).sampleCount == 2)
    }
}
