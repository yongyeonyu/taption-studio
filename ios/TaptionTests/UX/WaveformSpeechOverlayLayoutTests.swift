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

    @Test func resolvesSilenceSlicesAroundSpeechRanges() {
        let slices = WaveformSpeechOverlayLayout.silenceSlices(
            speechRanges: [
                WaveformSpeechRange(start: 2, end: 4),
                WaveformSpeechRange(start: 6, end: 7)
            ],
            visibleStart: 0,
            visibleEnd: 8
        )

        #expect(slices == [
            WaveformSpeechOverlaySlice(leadingFraction: 0.0, widthFraction: 0.25),
            WaveformSpeechOverlaySlice(leadingFraction: 0.5, widthFraction: 0.25),
            WaveformSpeechOverlaySlice(leadingFraction: 0.875, widthFraction: 0.125)
        ])
    }

    @Test func silenceSlicesCoverFullWindowWhenNoSpeechIsVisible() {
        let slices = WaveformSpeechOverlayLayout.silenceSlices(
            speechRanges: [WaveformSpeechRange(start: 0, end: 1)],
            visibleStart: 10,
            visibleEnd: 20
        )

        #expect(slices == [WaveformSpeechOverlaySlice(leadingFraction: 0, widthFraction: 1)])
    }

    @Test func silenceSlicesStayEmptyWhenVADHasNoKnownSpeechRanges() {
        let slices = WaveformSpeechOverlayLayout.silenceSlices(
            speechRanges: [],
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

    @MainActor
    @Test func waveformRenderPrimitiveFactoryBuildsBaselineSpeechAndColumns() throws {
        let settings = EditorInterfaceSettings(waveformFloor: 0, waveformHeightScale: 1)
        let drawingRect = CGRect(x: 0, y: 0, width: 120, height: 40)
        let waveformRect = CGRect(x: 0, y: 0, width: 120, height: 40)

        let primitives = WaveformRenderPrimitiveFactory.rectPrimitives(
            drawingRect: drawingRect,
            waveformRect: waveformRect,
            columns: [
                WaveformCacheColumn(peak: 0.5, height: 7, isSpeech: false),
                WaveformCacheColumn(peak: 1.0, height: 14, isSpeech: true)
            ],
            speechRanges: [WaveformSpeechRange(start: 1, end: 2)],
            visibleStart: 0,
            visibleEnd: 4,
            editorInterfaceSettings: settings
        )

        let baseline = try #require(primitives.first { $0.role == .waveformBaseline })
        #expect(baseline.rect == CGRect(x: 0, y: 19.5, width: 120, height: 1))

        let speechFill = try #require(primitives.first { $0.role == .vadSpeechFill })
        #expect(speechFill.rect == CGRect(x: 30, y: 1, width: 30, height: 38))

        let silenceFills = primitives.filter { $0.role == .vadSilenceFill }
        #expect(silenceFills.map(\.rect) == [
            CGRect(x: 0, y: 1, width: 30, height: 38),
            CGRect(x: 60, y: 1, width: 60, height: 38)
        ])

        #expect(primitives.filter { $0.role == .vadSpeechStroke }.count == 4)
        #expect(primitives.filter { $0.role == .waveformColumn }.count == 2)
    }
}
