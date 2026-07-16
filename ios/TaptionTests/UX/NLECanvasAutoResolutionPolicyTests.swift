import CoreGraphics
import Testing
@testable import Taption

struct NLECanvasAutoResolutionPolicyTests {
    @Test func PicksTheHighestResolutionClipByPixelArea() {
        let result = NLECanvasAutoResolutionPolicy.compute(
            clipSizes: [
                CGSize(width: 1280, height: 720),
                CGSize(width: 3840, height: 2160),
                CGSize(width: 1920, height: 1080)
            ],
            clipFPS: [30, 30, 30],
            fallbackFPS: 30
        )

        #expect(result?.width == 3840)
        #expect(result?.height == 2160)
    }

    @Test func PicksTheHighestFPSAcrossClips() {
        let result = NLECanvasAutoResolutionPolicy.compute(
            clipSizes: [CGSize(width: 1920, height: 1080), CGSize(width: 1920, height: 1080)],
            clipFPS: [30, 60],
            fallbackFPS: 24
        )

        #expect(result?.fps == FrameClockSync.normalizeFPS(60))
    }

    @Test func FallsBackToTheGivenFPSWhenNoClipReportsOne() {
        let result = NLECanvasAutoResolutionPolicy.compute(
            clipSizes: [CGSize(width: 1920, height: 1080)],
            clipFPS: [0, 0],
            fallbackFPS: 30
        )

        #expect(result?.fps == FrameClockSync.normalizeFPS(30))
    }

    @Test func ReturnsNilWhenNoClipHasAUsableSize() {
        #expect(NLECanvasAutoResolutionPolicy.compute(
            clipSizes: [CGSize(width: 0, height: 0)],
            clipFPS: [30],
            fallbackFPS: 30
        ) == nil)
        #expect(NLECanvasAutoResolutionPolicy.compute(
            clipSizes: [],
            clipFPS: [],
            fallbackFPS: 30
        ) == nil)
    }

    @Test func IgnoresZeroSizedClipsWhenPickingTheMax() {
        let result = NLECanvasAutoResolutionPolicy.compute(
            clipSizes: [CGSize(width: 0, height: 0), CGSize(width: 1280, height: 720)],
            clipFPS: [30],
            fallbackFPS: 30
        )

        #expect(result?.width == 1280)
        #expect(result?.height == 720)
    }
}
