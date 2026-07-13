import CoreGraphics
import Testing
@testable import Taption

@Suite struct NLEClipTapSeekPolicyTests {
    @Test func mapsClipTapToIntegerFrame() {
        #expect(NLEClipTapSeekPolicy.targetFrame(
            localX: 50,
            visualWidth: 100,
            startFrame: 120,
            endFrame: 180
        ) == 150)
    }

    @Test func clampsTapOutsideRenderedClip() {
        #expect(NLEClipTapSeekPolicy.targetFrame(
            localX: -20,
            visualWidth: 100,
            startFrame: 120,
            endFrame: 180
        ) == 120)
        #expect(NLEClipTapSeekPolicy.targetFrame(
            localX: 140,
            visualWidth: 100,
            startFrame: 120,
            endFrame: 180
        ) == 180)
    }
}
