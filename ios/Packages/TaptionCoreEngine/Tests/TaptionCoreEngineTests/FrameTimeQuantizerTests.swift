import Testing
@testable import TaptionCoreEngine

@Suite("TaptionCoreEngine frame time quantizer")
struct FrameTimeQuantizerTests {
    @Test func exactNTSCRateRoundTripsLongTimelines() {
        let fps = 60_000.0 / 1_001.0
        let totalFrames = 27_923
        let duration = FrameTimeQuantizer.time(for: totalFrames, fps: fps)

        #expect(
            FrameTimeQuantizer.frameCount(duration: duration, fps: fps)
                == totalFrames
        )
        #expect(FrameTimeQuantizer.rateSignature(fps: fps) == "60000/1001")
    }

    @Test func roundingAndNormalizedPositionsPreserveBoundaryIntent() {
        #expect(FrameTimeQuantizer.quantizedFrameValue(100.25, mode: .floor) == 100)
        #expect(FrameTimeQuantizer.quantizedFrameValue(100.5, mode: .nearest) == 101)
        #expect(FrameTimeQuantizer.quantizedFrameValue(100.01, mode: .ceil) == 101)
        #expect(
            FrameTimeQuantizer.frame(forNormalizedPosition: -1, totalFrames: 500)
                == 0
        )
        #expect(
            FrameTimeQuantizer.frame(forNormalizedPosition: 2, totalFrames: 500)
                == 500
        )
    }

    @Test func invalidRatesFailClosedToTheEstablishedFallback() {
        #expect(FrameTimeQuantizer.normalizeFPS(0) == FrameTimeQuantizer.defaultFPS)
        #expect(FrameTimeQuantizer.frame(for: .nan, fps: 60) == 0)
        #expect(FrameTimeQuantizer.time(for: -1, fps: 60) == 0)
    }
}
