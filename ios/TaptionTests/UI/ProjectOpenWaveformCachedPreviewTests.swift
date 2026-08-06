import AVFoundation
import XCTest
@testable import Taption

@MainActor
final class ProjectOpenWaveformCachedPreviewTests: XCTestCase {
    func testCachedWaveformPresentsBeforeBackgroundExtractionStarts() async {
        let expectedPeaks: [Float] = [0.1, 0.8, 0.3, 1.0]
        let expectedWaveform = WaveformPeakResult(
            waveform: expectedPeaks,
            duration: 4
        )
        let expectedCache = WaveformLowResolutionCache.build(
            peaks: expectedPeaks,
            duration: 4,
            fps: 30,
            sourceID: "cached-photo.mov"
        )
        let model = ContentViewModel(
            waveformAssetCachedPreviewLoader: { request in
                Task {
                    WaveformAsyncLoadResult(
                        requestID: request.requestID,
                        waveform: expectedWaveform,
                        cache: expectedCache,
                        elapsedMilliseconds: 2,
                        isCancelled: false,
                        cacheHit: true,
                        cacheSource: "disk"
                    )
                }
            }
        )
        defer { model.cancelWaveformLoad(resetState: true) }
        let session = model.beginMediaLoadSession()

        model.startProjectOpenCachedWaveformPreview(
            from: AVMutableComposition(),
            sourceID: "cached-photo.mov",
            cacheKey: "photo-library:test",
            requestID: session.waveformRequestID
        )

        for _ in 0..<100 where model.waveformPeaks != expectedPeaks {
            await Task.yield()
        }

        XCTAssertEqual(model.waveformPeaks, expectedPeaks)
        XCTAssertFalse(model.waveformCache.isEmpty)
        XCTAssertEqual(
            model.waveformLoadState,
            .loaded(
                requestID: session.waveformRequestID,
                peakCount: expectedPeaks.count,
                cacheLevelCount: expectedCache.levels.count
            )
        )
        XCTAssertNil(model.waveformLoadTask)
    }
}
