import Foundation
import Testing
@testable import Taption

struct SubtitleCutGapAlignmentPolicyTests {
    private let fps = 30.0

    @Test func shortGapUsesMidpointWhenNoCutOrVADExists() {
        let result = align(
            leftEnd: 30,
            rightStart: 54
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 42)
        #expect(frameRange(result.subtitles[1]).lowerBound == 42)
        #expect(result.closedGapCount == 1)
        #expect(result.midpointAlignedGapCount == 1)
        #expect(result.vadAlignedGapCount == 0)
        #expect(result.cutAlignedGapCount == 0)
        #expect(result.changedEdgeCount == 2)
    }

    @Test func VADBoundaryBeatsMidpointForShortGap() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            speechRanges: [WaveformSpeechRange(start: 0, end: 1.3)]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 39)
        #expect(frameRange(result.subtitles[1]).lowerBound == 39)
        #expect(result.vadAlignedGapCount == 1)
        #expect(result.midpointAlignedGapCount == 0)
    }

    @Test func ExactCutBeatsVADAndMidpointForShortGap() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            exactCutFrames: [45],
            speechRanges: [WaveformSpeechRange(start: 0, end: 1.3)]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 45)
        #expect(frameRange(result.subtitles[1]).lowerBound == 45)
        #expect(result.cutAlignedGapCount == 1)
        #expect(result.vadAlignedGapCount == 0)
        #expect(result.midpointAlignedGapCount == 0)
    }

    @Test func ThreeSecondGapIsClosedAtExactCut() {
        let result = align(
            leftEnd: 30,
            rightStart: 120,
            exactCutFrames: [75],
            speechRanges: [WaveformSpeechRange(start: 0, end: 1.3)]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 75)
        #expect(frameRange(result.subtitles[1]).lowerBound == 75)
        #expect(result.didChange)
        #expect(result.closedGapCount == 1)
        #expect(result.cutAlignedGapCount == 1)
    }

    @Test func OpposingExactEdgesRemainImmutable() {
        let result = align(
            leftEnd: 30,
            rightStart: 54,
            exactCutFrames: [30, 54]
        )

        #expect(frameRange(result.subtitles[0]).upperBound == 30)
        #expect(frameRange(result.subtitles[1]).lowerBound == 54)
        #expect(!result.didChange)
        #expect(result.closedGapCount == 0)
    }

    @Test func ExistingCutsSnapNearbyImportedEdgesWithoutChangingIdentityOrOrder() {
        let second = SubtitleSegment(index: 2, start: 1.8, end: 2.8, text: "Second", speaker: "B")
        let first = SubtitleSegment(index: 1, start: 0.2, end: 1.4, text: "First", speaker: "A")
        let source = [second, first]

        let result = SubtitleCutGapAlignmentPolicy.align(
            source,
            fps: fps,
            totalFrames: 120,
            exactCutFrames: [0, 45, 54],
            speechRanges: [],
            nearbyCutSnapThresholdFrames: 15
        )

        #expect(result.subtitles.map(\.id) == source.map(\.id))
        #expect(result.subtitles.map(\.text) == ["Second", "First"])
        #expect(result.subtitles.map(\.speaker) == ["B", "A"])
        #expect(frameRange(result.subtitles[1]).lowerBound == 0)
        #expect(frameRange(result.subtitles[1]).upperBound == 45)
        #expect(frameRange(result.subtitles[0]).lowerBound == 54)
        #expect(result.nearbyCutSnappedEdgeCount == 2)
    }

    private func align(
        leftEnd: Int,
        rightStart: Int,
        exactCutFrames: Set<Int> = [],
        speechRanges: [WaveformSpeechRange] = []
    ) -> SubtitleCutGapAlignmentResult {
        let source = [
            SubtitleSegment(
                index: 1,
                start: 0,
                end: FrameClockSync.time(for: leftEnd, fps: fps),
                text: "Left"
            ),
            SubtitleSegment(
                index: 2,
                start: FrameClockSync.time(for: rightStart, fps: fps),
                end: FrameClockSync.time(for: max(rightStart + 30, 150), fps: fps),
                text: "Right"
            )
        ]
        return SubtitleCutGapAlignmentPolicy.align(
            source,
            fps: fps,
            totalFrames: max(180, rightStart + 60),
            exactCutFrames: exactCutFrames,
            speechRanges: speechRanges,
            nearbyCutSnapThresholdFrames: 0,
            alignsNearbyCutEdges: false
        )
    }

    private func frameRange(_ segment: SubtitleSegment) -> ClosedRange<Int> {
        FrameClockSync.segmentFrameRange(for: segment, fps: fps)
    }
}
