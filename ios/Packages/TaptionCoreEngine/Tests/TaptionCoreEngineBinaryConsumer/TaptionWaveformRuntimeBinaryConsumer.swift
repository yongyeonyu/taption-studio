import CoreGraphics
import TaptionWaveformRuntime

/// Compile-only direct client of the sealed waveform runtime. This fixture is
/// typechecked against both XCFramework slices, never against package source.
func verifyTaptionWaveformRuntimeBinaryConsumer() {
    let tiles = WaveformRasterSafeWindowPolicy.rasterSafeTiles(
        WaveformRasterPixelWindow(startX: 0, width: 9_000),
        displayScale: 2
    )
    _ = tiles.count

    let window = WaveformRetainedPageWindow(originX: 500, width: 4_000)
    let presentation = WaveformRetainedPagePlan.exactPresentation(
        window: window,
        contentOffsetX: -1_000
    )
    _ = presentation.correctionX

    let pageGeometry = WaveformRetainedPageGeometry(
        originX: 500,
        contentWidth: 40_000,
        totalFrames: 1_000,
        contentOffsetX: -1_000
    )
    let currentGeometry = WaveformRetainedPageGeometry(
        contentWidth: 80_000,
        totalFrames: 1_000,
        contentOffsetX: -2_000
    )
    let transform = WaveformRetainedPagePlan.staleContentTransform(
        pageGeometry: pageGeometry,
        currentGeometry: currentGeometry
    )
    _ = transform.screenX(forPageLocalX: 0)
}
