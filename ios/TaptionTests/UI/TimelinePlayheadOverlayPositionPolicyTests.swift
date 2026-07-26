import CoreGraphics
import Testing
@testable import Taption

struct TimelinePlayheadOverlayPositionPolicyTests {
    @Test func livePositionCannotDetachTheBaseBridge() {
        let base = TimelinePlayheadBridge(xPosition: 10, topY: 20, bottomY: 30)
        let live = TimelinePlayheadBridge(xPosition: 40, topY: 50, bottomY: 60)

        #expect(
            TimelinePlayheadOverlayPositionPolicy.bridge(
                base: base,
                live: live,
                isLivePositionActive: true
            ) == base
        )
    }

    @Test func fixedCenterLivePositionKeepsAllPlayheadWidgetsAtBaseX() {
        let base = TimelinePlayheadBridge(xPosition: 10, topY: 20, bottomY: 30)
        let live = TimelinePlayheadBridge(xPosition: 400, topY: 20, bottomY: 30)

        #expect(
            TimelinePlayheadOverlayPositionPolicy.bridge(
                base: base,
                live: live,
                isLivePositionActive: true
            ) == base
        )
    }

    /// Regression tripwire for the owner's "playhead keeps jumping" report.
    /// The 2026-07-25 iPad log recorded 257 `playhead_overlay_detachment_detected`
    /// rows on a 1366pt viewport (center 683) while paused: the layout layer
    /// reported the legacy touch-mapped X (443.95 / 364.27 / 332.97) while the
    /// projection layer reported 683 — the two layers disagreed by up to 353pt.
    /// Under the absolute fixed-center contract both layers resolve to center,
    /// so the diagnostic must no longer be anomalous.
    @Test func fixedCenterPausedOverlayLayersAgreeOnCenter() {
        let viewportWidth: CGFloat = 1_366
        let centerX = FixedCenterPlayheadScrollPolicy.playheadX(viewportWidth: viewportWidth)
        #expect(centerX == 683)

        let base = TimelinePlayheadBridge(xPosition: centerX, topY: 0, bottomY: 100)
        // The stale projection value from the log's worst sample.
        let live = TimelinePlayheadBridge(xPosition: 927.7, topY: 0, bottomY: 100)
        let resolved = TimelinePlayheadOverlayPositionPolicy.bridge(
            base: base,
            live: live,
            isLivePositionActive: true
        )

        #expect(resolved.xPosition == centerX)
        let diagnostic = PlayheadOverlayDetachmentDiagnostic(
            baseX: base.xPosition,
            visualX: resolved.xPosition,
            liveProjectionX: live.xPosition,
            viewportWidth: viewportWidth,
            currentFrame: 48_167,
            totalFrames: 108_000,
            sliceOffsetY: 0,
            isLivePlaybackProjection: true,
            isPlaying: false
        )
        #expect(diagnostic.deltaX == 0)
        #expect(!diagnostic.isAnomalous)
    }

    @Test func committedPositionKeepsBaseBridge() {
        let base = TimelinePlayheadBridge(xPosition: 10, topY: 20, bottomY: 30)
        let live = TimelinePlayheadBridge(xPosition: 40, topY: 20, bottomY: 30)

        #expect(
            TimelinePlayheadOverlayPositionPolicy.bridge(
                base: base,
                live: live,
                isLivePositionActive: false
            ) == base
        )
    }
}
