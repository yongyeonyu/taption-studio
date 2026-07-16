import CoreGraphics
import Testing
@testable import Taption

struct SubtitleDensityStripPolicyTests {
    private let fps = 30.0
    // fps 30: (1,2)->[30,60], (3,4)->[90,120], (5,6)->[150,180].
    private let subtitles = [
        SubtitleSegment(index: 1, start: 1, end: 2, text: "A"),
        SubtitleSegment(index: 2, start: 3, end: 4, text: "B"),
        SubtitleSegment(index: 3, start: 5, end: 6, text: "C")
    ]

    @Test func FarApartSubtitlesStayDistinctBars() {
        let ranges = SubtitleDensityStripPolicy.mergedFrameRanges(
            subtitles: subtitles,
            fps: fps,
            mergeGapFrames: 5 // gaps are 30 frames -> no merge
        )

        #expect(ranges == [30...60, 90...120, 150...180])
    }

    @Test func CloseSubtitlesMergeIntoOneBar() {
        let ranges = SubtitleDensityStripPolicy.mergedFrameRanges(
            subtitles: subtitles,
            fps: fps,
            mergeGapFrames: 40 // 30-frame gaps collapse
        )

        #expect(ranges == [30...180])
    }

    @Test func GapSegmentsAreExcluded() {
        let withGap = subtitles + [SubtitleSegment(index: 4, start: 7, end: 8, text: "", isGap: true)]
        let ranges = SubtitleDensityStripPolicy.mergedFrameRanges(
            subtitles: withGap,
            fps: fps,
            mergeGapFrames: 5
        )

        #expect(ranges == [30...60, 90...120, 150...180])
    }

    @Test func OverlappingRangesMerge() {
        let overlapping = [
            SubtitleSegment(index: 1, start: 1, end: 3, text: "A"), // [30,90]
            SubtitleSegment(index: 2, start: 2, end: 4, text: "B")  // [60,120]
        ]
        let ranges = SubtitleDensityStripPolicy.mergedFrameRanges(
            subtitles: overlapping,
            fps: fps,
            mergeGapFrames: 0
        )

        #expect(ranges == [30...120])
    }

    @Test func EmptySubtitlesYieldNoBars() {
        #expect(SubtitleDensityStripPolicy.mergedFrameRanges(subtitles: [], fps: fps, mergeGapFrames: 5).isEmpty)
    }

    @Test func MergeGapFramesScalesWithContentWidth() {
        // 300pt content over 3000 frames -> 0.1 pt/frame -> 2pt ≈ 20 frames.
        #expect(SubtitleDensityStripPolicy.mergeGapFrames(contentWidth: 300, totalFrames: 3000, pixelSpan: 2) == 20)
        #expect(SubtitleDensityStripPolicy.mergeGapFrames(contentWidth: 0, totalFrames: 3000, pixelSpan: 2) == 0)
        #expect(SubtitleDensityStripPolicy.mergeGapFrames(contentWidth: 300, totalFrames: 0, pixelSpan: 2) == 0)
    }
}
