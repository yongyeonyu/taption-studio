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
}
