import CoreGraphics
import XCTest
@testable import Taption

@MainActor
final class NLEClipAvailabilityCacheTests: XCTestCase {
    func testRepeatedSignatureHitsAndMatchesFreshPlannerResult() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 120, endFrame: 180),
            mappedClip(id: "clip_c", order: 2, startFrame: 210, endFrame: 270)
        ]
        let cache = NLEClipAvailabilityCacheOwner()

        let first = cache.availability(
            for: clips,
            selectedClipID: "clip_b",
            timelineFPS: 30,
            minimumFrameCount: 1
        )
        XCTAssertEqual(first, freshAvailability(for: "clip_b", in: clips, timelineFPS: 30))
        XCTAssertEqual(cache.rebuildCount, 1)
        XCTAssertEqual(cache.hitCount, 0)

        let second = cache.availability(
            for: clips,
            selectedClipID: "clip_b",
            timelineFPS: 30,
            minimumFrameCount: 1
        )
        XCTAssertEqual(second, first)
        XCTAssertEqual(cache.rebuildCount, 1)
        XCTAssertEqual(cache.hitCount, 1)
    }

    func testSelectedClipChangeRebuildsAndMatchesFreshPlannerResult() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 120, endFrame: 180)
        ]
        let cache = NLEClipAvailabilityCacheOwner()
        _ = cache.availability(for: clips, selectedClipID: "clip_a", timelineFPS: 30, minimumFrameCount: 1)

        let result = cache.availability(
            for: clips,
            selectedClipID: "clip_b",
            timelineFPS: 30,
            minimumFrameCount: 1
        )

        XCTAssertEqual(result, freshAvailability(for: "clip_b", in: clips, timelineFPS: 30))
        XCTAssertEqual(cache.rebuildCount, 2)
        XCTAssertEqual(cache.hitCount, 0)
    }

    func testNeighborSourceChangeRebuildsEvenWhenSelectedClipIsUnchanged() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 180),
            mappedClip(id: "clip_c", order: 2, startFrame: 180, endFrame: 270)
        ]
        let cache = NLEClipAvailabilityCacheOwner()
        _ = cache.availability(for: clips, selectedClipID: "clip_b", timelineFPS: 30, minimumFrameCount: 1)

        let changedNeighborSource = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90, sourceStartFrame: 12),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 180),
            mappedClip(id: "clip_c", order: 2, startFrame: 180, endFrame: 270)
        ]
        let result = cache.availability(
            for: changedNeighborSource,
            selectedClipID: "clip_b",
            timelineFPS: 30,
            minimumFrameCount: 1
        )

        XCTAssertEqual(result, freshAvailability(for: "clip_b", in: changedNeighborSource, timelineFPS: 30))
        XCTAssertEqual(cache.rebuildCount, 2)
        XCTAssertEqual(cache.hitCount, 0)
    }

    func testTimelineFPSChangeRebuilds() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 180)
        ]
        let cache = NLEClipAvailabilityCacheOwner()
        _ = cache.availability(for: clips, selectedClipID: "clip_b", timelineFPS: 30, minimumFrameCount: 1)

        let result = cache.availability(
            for: clips,
            selectedClipID: "clip_b",
            timelineFPS: 60,
            minimumFrameCount: 1
        )

        XCTAssertEqual(result, freshAvailability(for: "clip_b", in: clips, timelineFPS: 60))
        XCTAssertEqual(cache.rebuildCount, 2)
        XCTAssertEqual(cache.hitCount, 0)
    }

    func testResetClearsCountersAndForcesNextRebuild() {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 90),
            mappedClip(id: "clip_b", order: 1, startFrame: 90, endFrame: 180)
        ]
        let cache = NLEClipAvailabilityCacheOwner()
        _ = cache.availability(for: clips, selectedClipID: "clip_b", timelineFPS: 30, minimumFrameCount: 1)
        _ = cache.availability(for: clips, selectedClipID: "clip_b", timelineFPS: 30, minimumFrameCount: 1)

        cache.reset()
        XCTAssertEqual(cache.rebuildCount, 0)
        XCTAssertEqual(cache.hitCount, 0)

        _ = cache.availability(for: clips, selectedClipID: "clip_b", timelineFPS: 30, minimumFrameCount: 1)
        XCTAssertEqual(cache.rebuildCount, 1)
        XCTAssertEqual(cache.hitCount, 0)
    }

    private func freshAvailability(
        for selectedClipID: String,
        in clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> NLEClipAvailabilityCacheResult {
        NLEClipAvailabilityCacheResult(
            selectedAvailability: NLEMulticlipTimelinePlanner.adjustmentAvailability(
                for: selectedClipID,
                in: clips,
                timelineFPS: timelineFPS,
                minimumFrameCount: 1
            ),
            moveAvailability: NLEMulticlipTimelinePlanner.moveAvailability(
                for: selectedClipID,
                in: clips
            )
        )
    }

    private func mappedClip(
        id: String,
        order: Int,
        startFrame: Int,
        endFrame: Int,
        fps: Double = 30,
        sourceStartFrame: Int = 0
    ) -> AISSProjectMappedClip {
        let duration = FrameClockSync.time(for: max(1, endFrame - startFrame), fps: 30)
        let sourceFrameCount = max(1, FrameClockSync.frameCount(duration: duration, fps: fps))
        return AISSProjectMappedClip(
            id: id,
            timelineTrackID: "video_track_0",
            timelineTrackType: "video",
            timelineTrackOrder: 0,
            order: order,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/\(id).mov"),
            displayName: "\(id).mov",
            timelineStartFrame: startFrame,
            timelineEndFrame: endFrame,
            timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
            timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
            sourceFrameCount: sourceFrameCount,
            sourceDuration: FrameClockSync.time(for: sourceFrameCount, fps: fps),
            sourceStartFrame: sourceStartFrame,
            sourceEndFrame: sourceStartFrame + sourceFrameCount,
            sourceMediaFrameCount: sourceStartFrame + sourceFrameCount,
            fps: fps,
            sourceSize: CGSize(width: 1920, height: 1080)
        )
    }
}
