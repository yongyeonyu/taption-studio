import CoreGraphics
import Testing
@testable import Taption

struct TimelinePlaybackFollowPolicyTests {
    @Test func returnsNilWhenPlayheadStaysInsideSafeBand() {
        // Playhead near the middle of the viewport — no scroll needed.
        let offset = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            currentContentOffsetX: -500,
            playheadContentX: 900
        )
        // playhead screen X = 900 - 500 = 400, inside [120, 940] band.
        #expect(offset == nil)
    }

    @Test func returnsNilWhenContentFitsViewport() {
        let offset = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1_000,
            contentWidth: 800,
            currentContentOffsetX: 0,
            playheadContentX: 750
        )
        #expect(offset == nil)
    }

    @Test func forwardExitJumpsSoPlayheadLandsAtLeadingInset() {
        // Playhead screen X past the right band → jump so it lands at the
        // leading inset (viewportWidth * 0.12 = 120).
        let offset = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            currentContentOffsetX: -500,
            playheadContentX: 1_460
        )
        // screen X = 1460 - 500 = 960 > rightBand(940) → exit.
        // new offset = leadingInset(120) - 1460 = -1340.
        #expect(offset == -1_340)
        // Verify the playhead lands at the leading inset after the jump.
        #expect(1_460 + (offset ?? 0) == 120)
    }

    @Test func reverseExitJumpsSoPlayheadLandsAtTrailingBand() {
        // Playhead screen X before the left band → jump so it lands near the
        // trailing edge (viewportWidth - trailingInset = 1000 - 60 = 940).
        let offset = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            currentContentOffsetX: -1_000,
            playheadContentX: 1_050
        )
        // screen X = 1050 - 1000 = 50 < leftBand(120) → reverse exit.
        // new offset = 940 - 1050 = -110.
        #expect(offset == -110)
        #expect(1_050 + (offset ?? 0) == 940)
    }

    @Test func noRedundantJumpNearEndOfTimeline() {
        // At the far-right boundary the trailing content sits inside the safe
        // band, so a playhead near the end must not trigger a redundant jump.
        let clampedRightOffset = TimelineViewportState.clampedContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            requestedContentOffsetX: -100_000
        )
        let offset = TimelinePlaybackFollowPolicy.pageJumpContentOffset(
            viewportWidth: 1_000,
            contentWidth: 4_000,
            currentContentOffsetX: clampedRightOffset,
            playheadContentX: 3_990
        )
        #expect(offset == nil)
    }

    @Test func flagDefaultsToLegacyContinuousFollow() {
        // Landed dark: page-jump is opt-in until the manager device-proofs it.
        #expect(TimelinePlaybackFollowPolicy.defaultUsesPageJumpFollow == false)
    }
}
