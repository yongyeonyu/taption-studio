import CoreGraphics
import Testing
@testable import Taption

struct FixedCenterPlayheadScrollPolicyTests {
    @Test func playheadIsViewportCenter() {
        #expect(FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: 1_000) == 500)
        #expect(FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: 0) == 0.5)
    }

    @Test func contentOffsetPlacesTimeUnderCenteredPlayhead() {
        let offset = FixedCenterPlayheadScrollPolicy.contentOffsetX(
            time: 12,
            pointsPerSecond: 50,
            viewportWidth: 1_000
        )

        // center 500 - 12s * 50pt/s = -100: the content carries the time, the
        // playhead never leaves 500.
        #expect(offset == -100)
        #expect(
            FixedCenterPlayheadScrollPolicy.contentX(time: 12, pointsPerSecond: 50) + offset
                == FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: 1_000)
        )
    }

    @Test func scrubFrameDeltaUsesContentScale() {
        #expect(
            FixedCenterPlayheadScrollPolicy.scrubFrameDelta(
                dragPointsX: -120,
                contentWidth: 1_200,
                totalFrames: 600
            ) == 60
        )
        #expect(
            FixedCenterPlayheadScrollPolicy.scrubFrameDelta(
                dragPointsX: 120,
                contentWidth: 1_200,
                totalFrames: 600,
                fineModeRatio: 0.5
            ) == -30
        )
    }

    @Test func clampStaysWithinMediaTime() {
        #expect(FixedCenterPlayheadScrollPolicy.clampedTime(-1, duration: 8) == 0)
        #expect(FixedCenterPlayheadScrollPolicy.clampedTime(9, duration: 8) == 8)
        #expect(FixedCenterPlayheadScrollPolicy.clampedTime(3, duration: 8) == 3)
    }

    @Test func fixedCenterPlaybackIsAnUnconditionalProductContract() {
        // Owner-approved 2026-07-25 absolute contract: the playhead stays at
        // one shared center X during playback and every navigation interaction.
        #expect(FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 1_000,
            viewportWidth: 1_000
        ))
    }

    @Test func shippedPolicyFixesCenterAtEveryZoomRegardlessOfPlayback() {
        #expect(FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 1_000,
            viewportWidth: 1_000
        ))
        #expect(FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 999.9,
            viewportWidth: 1_000
        ))
        #expect(FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 1_500,
            viewportWidth: 1_000
        ))
        #expect(!FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 0,
            viewportWidth: 1_000
        ))
        #expect(!FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: .infinity,
            viewportWidth: 1_000
        ))
    }

    @Test func fitToViewKeepsPlayheadCenteredAndMovesContent() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: TimelineZoomState.fitScale)
        )

        #expect(layout.contentWidth == 1_000)
        #expect(layout.contentOffsetX == 250)
        #expect(layout.playheadScreenX == 500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func zoomedLayoutDerivesOffsetFromFrame() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )

        #expect(layout.playheadScreenX == 500)
        #expect(layout.contentOffsetX == -500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func idleMediaStartKeepsPlayheadCenteredWithLeadingBlankCanvas() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 0,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )

        #expect(layout.playheadScreenX == 500)
        #expect(layout.contentOffsetX == 500)
    }

    @Test func idleMediaEndKeepsPlayheadCenteredWithTrailingBlankCanvas() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 1_000,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )

        #expect(layout.playheadScreenX == 500)
        #expect(layout.contentOffsetX == -3_500)
    }

    @Test func zoomedDirectTouchKeepsPlayheadCenteredWhileContentTranslates() {
        let first = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )
        let second = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 375,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )

        #expect(first.playheadScreenX == 500)
        #expect(second.playheadScreenX == 500)
        #expect(first.contentOffsetX == -500)
        #expect(second.contentOffsetX == -1_000)
    }

    @Test func fitZoomKeepsPlayheadCenteredAndTranslatesContent() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 300,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 1)
        )

        #expect(layout.playheadScreenX == 500)
        #expect(layout.contentOffsetX == 250)
    }

}
