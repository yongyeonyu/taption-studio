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

        #expect(offset == -100)
        let roundTrip = FixedCenterPlayheadScrollPolicy.timeUnderPlayhead(
            contentOffsetX: offset,
            pointsPerSecond: 50,
            viewportWidth: 1_000
        )
        #expect(abs(roundTrip - 12) < 0.0001)
    }

    @Test func scrubDeltaMovesTimeOppositeContentDrag() {
        let normal = FixedCenterPlayheadScrollPolicy.scrubTimeDelta(
            dragPointsX: 100,
            pointsPerSecond: 50
        )
        let fine = FixedCenterPlayheadScrollPolicy.scrubTimeDelta(
            dragPointsX: 100,
            pointsPerSecond: 50,
            fineModeRatio: 0.25
        )

        #expect(normal == -2)
        #expect(fine == -0.5)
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

    @Test func clampAndSnapStayWithinMediaTime() {
        #expect(FixedCenterPlayheadScrollPolicy.clampedTime(-1, duration: 8) == 0)
        #expect(FixedCenterPlayheadScrollPolicy.clampedTime(9, duration: 8) == 8)
        #expect(FixedCenterPlayheadScrollPolicy.frameSnapped(1.49, framesPerSecond: 10) == 1.5)
    }

    @Test func centerAnchoredZoomPreservesTimeUnderPlayhead() {
        let offset = FixedCenterPlayheadScrollPolicy.contentOffsetXPreservingCenter(
            timeUnderPlayhead: 4,
            newPointsPerSecond: 200,
            viewportWidth: 1_000
        )
        let time = FixedCenterPlayheadScrollPolicy.timeUnderPlayhead(
            contentOffsetX: offset,
            pointsPerSecond: 200,
            viewportWidth: 1_000
        )

        #expect(offset == -300)
        #expect(abs(time - 4) < 0.0001)
    }

    @Test func directTouchPlayheadIsProductDefault() {
        // Owner-approved 2026-07-23: fixed-center remains an internal A/B
        // override only; shipped direct touch moves the visible playhead.
        #expect(FixedCenterPlayheadScrollPolicy.defaultIsEnabled == false)
        #expect(FixedCenterPlayheadScrollPolicy.isEnabled == false)
    }

    @Test func shippedPolicyNeverFixesCenterAtAnyZoom() {
        #expect(!FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 1_000,
            viewportWidth: 1_000
        ))
        #expect(!FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 999.9,
            viewportWidth: 1_000
        ))
        #expect(!FixedCenterPlayheadScrollPolicy.usesFixedCenter(
            contentWidth: 1_500,
            viewportWidth: 1_000
        ))
    }

    @Test func fitToViewMovesPlayheadAcrossTimelineByDefault() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: TimelineZoomState.fitScale),
            viewportState: TimelineViewportState(contentOffsetX: -500)
        )

        #expect(layout.contentWidth == 1_000)
        #expect(layout.contentOffsetX == 0)
        #expect(layout.playheadScreenX == 250)
        #expect(layout.isPlayheadVisible)
    }

    @Test func viewportLayoutUsesCenteredPlayheadWhenExplicitlyEnabled() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 2),
            viewportState: TimelineViewportState(contentOffsetX: -123),
            displayScale: 2,
            usesFixedCenterPlayhead: true
        )

        #expect(layout.playheadScreenX == 500)
        #expect(layout.contentOffsetX == 0)
        #expect(layout.isPlayheadVisible)
    }

    @Test func viewportLayoutMovesPlayheadAtZoomedScaleByDefault() {
        // Default product path keeps an already-visible viewport transform and
        // moves the playhead to its exact frame X.
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -500)
        )

        #expect(layout.playheadScreenX == 500)
        #expect(layout.contentOffsetX == -500)
        #expect(layout.isPlayheadVisible)
    }

    @Test func idleMediaStartKeepsPlayheadInsideLeadingInteractionInset() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 0,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )

        #expect(layout.playheadScreenX == 36)
        #expect(layout.contentOffsetX == 36)
    }

    @Test func idleMediaEndKeepsPlayheadInsideTrailingInteractionInset() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 1_000,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4)
        )

        #expect(layout.playheadScreenX == 964)
        #expect(layout.contentOffsetX == -3_036)
    }

    @Test func zoomedDirectTouchKeepsPlayheadAtExactTouchMappedX() {
        let viewportState = TimelineViewportState(contentOffsetX: -500)
        let first = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: viewportState,
            keepsPlayheadVisible: false
        )
        let second = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 375,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 4),
            viewportState: viewportState,
            keepsPlayheadVisible: false
        )

        #expect(first.playheadScreenX == 500)
        #expect(second.playheadScreenX == 1_000)
        #expect(first.contentOffsetX == second.contentOffsetX)
    }

    @Test func fitZoomMovesPlayheadAcrossTimelineByDefault() {
        // At displayed 0% the whole timeline is already visible, so dragging
        // maps directly to the fitted timeline and moves the playhead itself.
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 300,
            totalFrames: 1_200,
            zoomState: TimelineZoomState(scale: 1)
        )

        #expect(layout.playheadScreenX == 250)
        #expect(layout.contentOffsetX == 0)
    }

    @Test func viewportLayoutKeepsLegacyOffsetWhenFixedCenterDisabled() {
        let layout = TimelineViewportLayout.make(
            viewportWidth: 1_000,
            currentFrame: 250,
            totalFrames: 1_000,
            zoomState: TimelineZoomState(scale: 2),
            viewportState: TimelineViewportState(contentOffsetX: -123),
            displayScale: 2,
            usesFixedCenterPlayhead: false
        )

        #expect(layout.contentOffsetX == -123)
        #expect(layout.playheadScreenX == 377)
    }
}
