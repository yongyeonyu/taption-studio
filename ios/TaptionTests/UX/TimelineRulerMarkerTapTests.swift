import CoreGraphics
import Foundation
import Testing
@testable import Taption

@MainActor
struct TimelineRulerMarkerTapTests {
    private func run(
        moves: [CGPoint] = [],
        end: CGPoint = CGPoint(x: 600, y: 10),
        elapsed: TimeInterval = 0.1,
        cancelled: Bool = false
    ) -> (tapped: [Int], scrubbed: [Int]) {
        let coordinator = TimelineViewportScrubTouchOverlay.Coordinator()
        coordinator.layout = TimelineViewportLayout(
            viewportWidth: 1_000, contentWidth: 2_000, contentOffsetX: 0,
            playheadContentX: 500, playheadScreenX: 500, isPlayheadVisible: true
        )
        coordinator.totalFrames = 2_000
        coordinator.playheadScreenX = 500
        coordinator.scrubSurface = .waveformDrag
        // The layout still describes frame 500; the live playhead is at 900.
        coordinator.liveAnchorFrame = { 900 }
        var clock: TimeInterval = 10
        coordinator.uptime = { clock }
        var tapped: [Int] = []
        var scrubbed: [Int] = []
        coordinator.onScrubFrame = { frame, _ in scrubbed.append(frame) }
        coordinator.onSurfaceTap = { _, _, frame in tapped.append(frame) }
        coordinator.handleTouch(phase: .began, location: CGPoint(x: 600, y: 10))
        for point in moves { coordinator.handleTouch(phase: .moved, location: point) }
        clock += elapsed
        coordinator.handleTouch(phase: cancelled ? .cancelled : .ended, location: end)
        coordinator.surfaceTapRecognized()
        return (tapped, scrubbed)
    }

    @Test func shortTapReportsTheTouchedFrameFromTheLivePlayhead() {
        let result = run()
        #expect(result.tapped == [1_000])
        #expect(result.scrubbed.allSatisfy { $0 == 900 })
    }

    @Test func dragAndHoldAreNotTaps() {
        let drag = run(moves: [CGPoint(x: 700, y: 10)], end: CGPoint(x: 700, y: 10))
        #expect(drag.tapped.isEmpty)
        #expect(drag.scrubbed.last != 900)
        // A drag that returns to its start is still a drag.
        #expect(run(moves: [CGPoint(x: 700, y: 10)]).tapped.isEmpty)
        #expect(run(elapsed: 0.6).tapped.isEmpty)
    }

    /// Another recognizer cancels the overlay's touch at lift-off (seen on the
    /// iPad, `night1`); the tap must survive it.
    @Test func tapSurvivesACancelledTouch() {
        #expect(run(cancelled: true).tapped == [1_000])
    }

    @Test func tapOnAMarkerEditsItAndElsewhereAdds() {
        let marker = TimelineMarker(id: "a", frame: 100)
        func action(_ frame: Int) -> TimelineRulerMarkerTapPolicy.Action {
            TimelineRulerMarkerTapPolicy.action(
                frame: frame, markers: [marker], contentWidth: 2_000, totalFrames: 2_000
            )
        }
        #expect(action(122) == .edit(marker))
        #expect(action(123) == .add(frame: 123))
    }

    @Test func tapOutsideTheMediaIsIgnored() {
        #expect(TimelineRulerMarkerTapPolicy.frame(
            touchX: 100, playheadScreenX: 500, anchorFrame: 0,
            contentWidth: 2_000, totalFrames: 2_000
        ) == nil)
    }
}
