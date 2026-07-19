import Testing
@testable import Taption

struct FrameTimeQuantizerTests {
    @Test func exactNTSCFrameCountRoundTripsThroughTime() {
        let fps = 60_000.0 / 1_001.0
        let totalFrames = 27_923
        let duration = FrameTimeQuantizer.time(
            for: totalFrames,
            fps: fps
        )

        #expect(
            FrameTimeQuantizer.frameCount(
                duration: duration,
                fps: fps
            ) == totalFrames
        )
        #expect(
            abs(duration - (Double(totalFrames) * 1_001.0 / 60_000.0))
                < 0.000_000_001
        )
    }

    @Test func normalizedPositionsClampAndQuantizeToAbsoluteEndpoints() {
        #expect(
            FrameTimeQuantizer.frame(
                forNormalizedPosition: -1,
                totalFrames: 27_923
            ) == 0
        )
        #expect(
            FrameTimeQuantizer.frame(
                forNormalizedPosition: 1,
                totalFrames: 27_923
            ) == 27_923
        )
        #expect(
            FrameTimeQuantizer.frame(
                forNormalizedPosition: 2,
                totalFrames: 27_923
            ) == 27_923
        )
    }

    @Test func explicitRoundingModesPreserveFrameBoundaryIntent() {
        #expect(
            FrameTimeQuantizer.quantizedFrameValue(
                100.25,
                mode: .floor
            ) == 100
        )
        #expect(
            FrameTimeQuantizer.quantizedFrameValue(
                100.5,
                mode: .nearest
            ) == 101
        )
        #expect(
            FrameTimeQuantizer.quantizedFrameValue(
                100.01,
                mode: .ceil
            ) == 101
        )
    }
}
