import Testing
@testable import Taption

struct WaveformVisibleRegionLayoutTests {
    @Test func detailedWaveformUsesSymmetricPercentageInsetsAroundClipCenter() {
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 100)
        let drawingRect = DetailedWaveformLayout.drawingRect(in: bounds)

        #expect(DetailedWaveformLayout.verticalInsetRatio == 0.05)
        #expect(drawingRect.minY == 5)
        #expect(drawingRect.maxY == 95)
        #expect(drawingRect.midY == bounds.midY)
    }

    @Test func resolvesFullWidthWhenVisibleRangeStaysInsideVideoDuration() {
        let layout = WaveformVisibleRegionLayout.resolve(
            visibleRange: 10.0...20.0,
            waveformDuration: 60.0
        )

        #expect(layout?.sampleStart == 10.0)
        #expect(layout?.sampleEnd == 20.0)
        #expect(layout?.leadingFraction == 0.0)
        #expect(layout?.widthFraction == 1.0)
    }

    @Test func resolvesTrailingBlankTailWhenVisibleRangeRunsPastVideoEnd() {
        let layout = WaveformVisibleRegionLayout.resolve(
            visibleRange: 50.0...70.0,
            waveformDuration: 60.0
        )

        #expect(layout?.sampleStart == 50.0)
        #expect(layout?.sampleEnd == 60.0)
        #expect(layout?.leadingFraction == 0.0)
        #expect(layout?.widthFraction == 0.5)
    }

    @Test func returnsNilWhenVisibleRangeStartsAfterVideoEnd() {
        let layout = WaveformVisibleRegionLayout.resolve(
            visibleRange: 61.0...70.0,
            waveformDuration: 60.0
        )

        #expect(layout == nil)
    }

    @Test func resolvesUnclampedOverscrollLeftCorrectly() {
        let layout = WaveformVisibleRegionLayout.resolve(
            visibleRange: -10.0...40.0,
            waveformDuration: 60.0
        )

        #expect(layout?.sampleStart == 0.0)
        #expect(layout?.sampleEnd == 40.0)
        #expect(layout?.leadingFraction == 0.2)
        #expect(layout?.widthFraction == 0.8)
    }

    @Test func resolvesUnclampedOverscrollRightCorrectly() {
        let layout = WaveformVisibleRegionLayout.resolve(
            visibleRange: 50.0...90.0,
            waveformDuration: 60.0
        )

        #expect(layout?.sampleStart == 50.0)
        #expect(layout?.sampleEnd == 60.0)
        #expect(layout?.leadingFraction == 0.0)
        #expect(layout?.widthFraction == 0.25)
    }
}
