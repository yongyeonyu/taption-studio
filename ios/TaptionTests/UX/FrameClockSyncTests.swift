import Testing
@testable import Taption

struct FrameClockSyncTests {
    @Test func snapsSecondsToNearestFrameLikeDesktopTimeline() {
        #expect(FrameClockSync.frame(for: 1.49, fps: 30, mode: .floor) == 44)
        #expect(FrameClockSync.frame(for: 1.49, fps: 30, mode: .nearest) == 45)
        #expect(FrameClockSync.time(for: 45, fps: 30) == 1.5)
        #expect(FrameClockSync.clockText(frame: 45, fps: 30) == "00:01")
    }

    @Test func findsActiveSubtitleByFrameRange() {
        let segment = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "Selected")
        let outside = SubtitleSegment(index: 2, start: 3.0, end: 4.0, text: "Next")

        #expect(FrameClockSync.activeSegmentID(in: [segment, outside], currentFrame: 0, fps: 30) == nil)
        #expect(FrameClockSync.activeSegmentID(in: [segment, outside], currentFrame: 30, fps: 30) == segment.id)
        #expect(FrameClockSync.activeSegmentID(in: [segment, outside], currentFrame: 60, fps: 30) == nil)
        #expect(FrameClockSync.activeSegmentID(in: [segment, outside], currentFrame: 90, fps: 30) == outside.id)
        #expect(FrameClockSync.activeSegmentID(in: [segment, outside], currentFrame: 130, fps: 30) == nil)
    }

    @Test func findsActiveSubtitleEvenWhenInputOrderIsUnsorted() {
        let unsorted = [
            SubtitleSegment(index: 20, start: 5.0, end: 6.0, text: "Later"),
            SubtitleSegment(index: 10, start: 1.0, end: 2.0, text: "Middle"),
            SubtitleSegment(index: 30, start: 0.0, end: 1.0, text: "Earlier"),
            SubtitleSegment(index: 40, start: 2.0, end: 3.0, text: "Later2")
        ]

        #expect(FrameClockSync.activeSegmentID(in: unsorted, currentFrame: 45, fps: 30) == unsorted[1].id)
        #expect(FrameClockSync.activeSegmentID(in: unsorted, currentFrame: 15, fps: 30) == unsorted[2].id)
        #expect(FrameClockSync.activeSegmentID(in: unsorted, currentFrame: 165, fps: 30) == unsorted[0].id)
    }

    @Test func findsActiveGapSegmentWhenTimelineRowsIncludeSilence() {
        let gap = SubtitleSegment(index: 1, start: 1.0, end: 2.0, text: "", isGap: true)
        let subtitle = SubtitleSegment(index: 2, start: 2.0, end: 3.0, text: "Next")

        #expect(FrameClockSync.activeSegmentID(in: [gap, subtitle], currentFrame: 45, fps: 30) == gap.id)
        #expect(FrameClockSync.activeSegmentID(in: [gap, subtitle], currentFrame: 75, fps: 30) == subtitle.id)
    }

    @Test func segmentFrameRangeCoversImportedTimeWithoutNearestRoundingDrift() {
        let segment = SubtitleSegment(index: 1, start: 1.034, end: 1.067, text: "Frame range")
        let range = FrameClockSync.segmentFrameRange(for: segment, fps: 30)

        #expect(range.lowerBound == 31)
        #expect(range.upperBound == 32)
    }

    @Test func maxUpperFrameMatchesLargestSegmentRangeEnd() {
        let first = SubtitleSegment(index: 1, start: 0, end: 1.2, text: "first")
        let second = SubtitleSegment(index: 2, start: 2.1, end: 2.9, text: "second")

        #expect(FrameClockSync.maxUpperFrame(for: [first, second], fps: 30) == 87)
    }

    @Test func maxUpperFrameReturnsZeroWhenNoSegments() {
        #expect(FrameClockSync.maxUpperFrame(for: [], fps: 30) == 0)
    }

    @Test func ntscFrameCMTimeUsesExact29Point97TimebaseAtSecondBoundary() {
        let cmTime = FrameClockSync.cmTime(for: 30, fps: 29.97)

        #expect(cmTime.value == 30_030)
        #expect(cmTime.timescale == 30_000)
        #expect(abs(cmTime.seconds - 1.001) < 0.000_000_1)
    }
}
