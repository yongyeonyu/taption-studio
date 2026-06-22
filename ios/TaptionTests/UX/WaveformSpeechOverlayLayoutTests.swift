import Testing
@testable import Taption

struct WaveformSpeechOverlayLayoutTests {
    @Test func resolvesOverlaySliceInsideVisibleWindow() {
        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: [WaveformSpeechRange(start: 12, end: 14)],
            visibleStart: 10,
            visibleEnd: 20
        )

        #expect(slices == [WaveformSpeechOverlaySlice(leadingFraction: 0.2, widthFraction: 0.2)])
    }

    @Test func clampsOverlaySliceAtVisibleWindowEdges() {
        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: [
                WaveformSpeechRange(start: 8, end: 12),
                WaveformSpeechRange(start: 18, end: 24)
            ],
            visibleStart: 10,
            visibleEnd: 20
        )

        #expect(
            slices == [
                WaveformSpeechOverlaySlice(leadingFraction: 0.0, widthFraction: 0.2),
                WaveformSpeechOverlaySlice(leadingFraction: 0.8, widthFraction: 0.2)
            ]
        )
    }

    @Test func skipsSpeechRangesOutsideVisibleWindow() {
        let slices = WaveformSpeechOverlayLayout.slices(
            speechRanges: [
                WaveformSpeechRange(start: 0, end: 1),
                WaveformSpeechRange(start: 21, end: 25)
            ],
            visibleStart: 10,
            visibleEnd: 20
        )

        #expect(slices.isEmpty)
    }

    @Test func snappedAndMergedSpeechRangesUsesFrameBoundaries() {
        let ranges = WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges(
            [
                WaveformSpeechRange(start: 0.01, end: 0.06),
                WaveformSpeechRange(start: 0.06, end: 0.11),
                WaveformSpeechRange(start: 0.40, end: 0.46)
            ],
            fps: 30
        )

        #expect(ranges == [
            WaveformSpeechRange(start: 0, end: 3.0 / 30.0),
            WaveformSpeechRange(start: 12.0 / 30.0, end: 14.0 / 30.0)
        ])
    }

    @Test func speechRangeRenderMemoReusesMatchingSnappedRanges() {
        let memo = WaveformSpeechRangeRenderMemo()
        let sourceRanges = [
            WaveformSpeechRange(start: 0.01, end: 0.06),
            WaveformSpeechRange(start: 0.06, end: 0.11),
            WaveformSpeechRange(start: 0.40, end: 0.46)
        ]

        let first = memo.snappedAndMergedSpeechRanges(sourceRanges, sourceID: "video-a", fps: 30)
        let second = memo.snappedAndMergedSpeechRanges(sourceRanges, sourceID: "video-a", fps: 30)

        #expect(first == second)
        #expect(first == WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges(sourceRanges, fps: 30))
        #expect(memo.debugComputationCount == 1)
    }

    @Test func speechRangeRenderMemoInvalidatesWhenSourceFPSOrRangesChange() {
        let memo = WaveformSpeechRangeRenderMemo()
        let sourceRanges = [
            WaveformSpeechRange(start: 0.01, end: 0.06),
            WaveformSpeechRange(start: 0.40, end: 0.46)
        ]

        _ = memo.snappedAndMergedSpeechRanges(sourceRanges, sourceID: "video-a", fps: 30)
        _ = memo.snappedAndMergedSpeechRanges(sourceRanges, sourceID: "video-b", fps: 30)
        _ = memo.snappedAndMergedSpeechRanges(sourceRanges, sourceID: "video-b", fps: 60)
        _ = memo.snappedAndMergedSpeechRanges(
            sourceRanges + [WaveformSpeechRange(start: 0.80, end: 0.90)],
            sourceID: "video-b",
            fps: 60
        )

        #expect(memo.debugComputationCount == 4)
    }
}
