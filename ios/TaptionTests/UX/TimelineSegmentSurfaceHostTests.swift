import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import Taption

/// #6 slice-2 host regression: a config change (e.g. white-mode palette
/// toggle) while the render clock is idle must schedule a re-raster from
/// the retained inputs instead of clearing the surface and waiting for a
/// tick that never comes (black segment band).
@MainActor
struct TimelineSegmentSurfaceHostTests {
    private func config(subtitleFill: UIColor) -> TimelineSegmentSurfaceLayerConfig {
        TimelineSegmentSurfaceLayerConfig(
            topY: 0,
            height: 44,
            gapFillColor: .darkGray,
            subtitleFillColor: subtitleFill,
            displayScale: 2
        )
    }

    private var snapshot: TimelineSnapshot {
        TimelineSnapshot(
            documentVersion: 1,
            totalFrames: 1_000,
            fps: 30,
            segments: [
                .init(id: UUID(), startFrame: 0, endFrame: 500, isGap: false),
                .init(id: UUID(), startFrame: 500, endFrame: 1_000, isGap: true)
            ],
            clips: []
        )
    }

    private var pausedFrameInput: TimelineFrameInput {
        TimelineFrameInput(
            playheadTime: 1,
            playheadFrame: 30,
            contentOffsetX: 0,
            contentWidth: 800,
            viewportWidth: 400,
            isPlaying: false
        )
    }

    @Test func configureChangeWhilePausedSchedulesReRasterFromRetainedInputs() async {
        let host = TimelineSegmentSurfaceHostUIView()
        host.configure(config(subtitleFill: .systemBlue))
        // No frame consumed yet: nothing retained, nothing to raster.
        #expect(host.scheduledRasterCountForTesting == 0)

        // One paused frame retains (snapshot, frameInput) and schedules
        // the initial raster.
        host.applyFrame(snapshot: snapshot, frameInput: pausedFrameInput)
        #expect(host.scheduledRasterCountForTesting == 1)

        // Config change while the initial raster is still queued: the
        // immediate re-raster coalesces into the queued one, and the queued
        // block reschedules for the new config once it drains — previously
        // it dropped silently and left the cleared surface black.
        host.configure(config(subtitleFill: .white))
        #expect(host.scheduledRasterCountForTesting == 1)
        await drainMainQueue()
        #expect(host.scheduledRasterCountForTesting == 2)

        // Unchanged config schedules nothing new.
        await drainMainQueue()
        let settled = host.scheduledRasterCountForTesting
        host.configure(config(subtitleFill: .white))
        #expect(host.scheduledRasterCountForTesting == settled)
    }

    private func drainMainQueue() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
    }

    @Test func settlingTickFeedsSegmentSurfaceConsumerWhilePaused() {
        let clock = TimelineRenderClock()
        clock.updateSnapshot(snapshot)
        var consumedCount = 0
        clock.setSegmentSurfaceConsumer { _, _ in
            consumedCount += 1
        }

        // Idle (paused) clock: a settling tick hands the consumer one frame
        // so a freshly attached host can raster without playback.
        clock.requestSettlingTick()
        #expect(consumedCount == 1)
    }
}
