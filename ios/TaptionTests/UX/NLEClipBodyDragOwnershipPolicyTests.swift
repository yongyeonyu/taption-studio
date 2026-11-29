import Testing
@testable import Taption

/// WAVJMP1129: a drag on a clip body has one frame owner, and the waveform
/// canvas scrub starts from the live playhead, not a stale layout.
@MainActor
@Suite struct NLEClipBodyDragOwnershipPolicyTests {
    @Test func waveformScrubAnchorsOnTheLiveFrameOverAStaleLayout() {
        // Device evidence: layout said ~0 while the playhead was at 1350.
        #expect(NLEClipBodyDragOwnershipPolicy.waveformScrubAnchorFrame(
            liveFrame: 1350, layoutFrame: 0, totalFrames: 5400) == 1350)
    }

    @Test func waveformScrubFallsBackToTheLayoutWithoutALiveFrame() {
        #expect(NLEClipBodyDragOwnershipPolicy.waveformScrubAnchorFrame(
            liveFrame: nil, layoutFrame: 812, totalFrames: 5400) == 812)
    }

    @Test func clipBodyPanYieldsWhileTheCanvasOwnsTheTouch() {
        #expect(!NLEClipBodyDragOwnershipPolicy.clipBodyPanPublishes(canvasScrubOwnsTouch: true))
        #expect(NLEClipBodyDragOwnershipPolicy.clipBodyPanPublishes(canvasScrubOwnsTouch: false))
    }

    @Test func ownershipFollowsTheCanvasThatClaimedIt() {
        let ownership = NLEClipBodyDragOwnership()
        let claimer = NSObjectBox()
        let other = NSObjectBox()
        #expect(!ownership.canvasScrubOwnsTouch)
        ownership.setCanvasTouchActive(true, owner: claimer)
        #expect(ownership.canvasScrubOwnsTouch)
        ownership.setCanvasTouchActive(false, owner: other)
        #expect(ownership.canvasScrubOwnsTouch)
        ownership.setCanvasTouchActive(false, owner: claimer)
        #expect(!ownership.canvasScrubOwnsTouch)
    }
}

private final class NSObjectBox {}
