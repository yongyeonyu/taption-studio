import Testing
@testable import Taption

struct WaveformVisibleRegionLayoutTests {
    @Test func videoFrameDurationIsAlwaysAuthoritativeForWaveformLayout() {
        let duration = WaveformVideoDurationContract.authoritativeDuration(
            totalFrames: 103_849,
            fps: 59.94005994005993,
            fallback: 1_700
        )

        #expect(abs(duration - 1_732.5474833333335) < 0.000_000_1)
    }

    @Test func waveformDurationFallsBackOnlyWithoutValidVideoFrames() {
        #expect(
            WaveformVideoDurationContract.authoritativeDuration(
                totalFrames: 0,
                fps: 59.94,
                fallback: 42.5
            ) == 42.5
        )
    }

    @Test func detailedWaveformKeepsPercentageInsetsInsideItsLane() {
        let bounds = CGRect(x: 0, y: 0, width: 320, height: 100)
        let drawingRect = DetailedWaveformLayout.drawingRect(in: bounds)

        #expect(DetailedWaveformLayout.verticalInsetRatio == 0.05)
        #expect(drawingRect.minY == 5)
        #expect(drawingRect.maxY == 95)
        #expect(drawingRect.midY == bounds.midY)
    }

    @Test func detailedWaveformMirrorsOneEnvelopeAroundTheCenterBaseline() {
        let bounds = CGRect(x: 0, y: 5, width: 320, height: 90)
        let column = DetailedWaveformLayout.symmetricColumnRect(
            x: 12,
            width: 3,
            amplitude: 20,
            in: bounds,
            displayScale: 2
        )

        #expect(column == CGRect(x: 12, y: 30, width: 3, height: 40))
        #expect(column.midY == bounds.midY)
        #expect(bounds.midY - column.minY == column.maxY - bounds.midY)
    }

    @Test func retainedDragWaveformSamplesAtDevicePixelResolution() {
        #expect(
            DetailedWaveformLayout.highResolutionColumnCount(
                width: 320,
                displayScale: 2
            ) == 640
        )
        #expect(
            DetailedWaveformLayout.highResolutionColumnCount(
                width: 320.25,
                displayScale: 2
            ) == 641
        )
    }

    @Test func clipSegmentFillUsesTheCompleteWaveformLaneHeight() {
        let rect = NLEClipSegmentBoxesLayout.fullHeightRect(
            startX: 12,
            width: 80,
            widgetHeight: 96
        )

        #expect(rect == CGRect(x: 12, y: 0, width: 80, height: 96))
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
