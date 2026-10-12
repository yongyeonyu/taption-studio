import XCTest
import TaptionCoreEngine
@testable import Taption

final class SilenceCutEditPlannerTests: XCTestCase {
    private func sourceClip() -> NLETimelineClip {
        NLETimelineClip(
            id: "video", trackID: "track", trackType: "video",
            trackOrder: 0, order: 0,
            timelineStartFrame: 0, timelineEndFrame: 300,
            sourceStartFrame: 0, sourceEndFrame: 300,
            sourceMediaFrameCount: 300, sourceFPS: 30,
            sourceInstanceID: "source", isVideo: true
        )
    }

    func testSplitOnlyPreservesMediaAndDeleteRipplesExactFrames() throws {
        let silence = [0..<24, 66..<84, 126..<300]
        let split = try SilenceCutEditPlanner.plan(
            clips: [sourceClip()], silenceRanges: silence,
            totalFrames: 300, fps: 30, autoDelete: false
        )
        XCTAssertEqual(split.splitFrames, [24, 66, 84, 126])
        XCTAssertEqual(split.clips.map(\.timelineFrameCount).reduce(0, +), 300)
        XCTAssertEqual(split.removedFrameCount, 0)

        let deleted = try SilenceCutEditPlanner.plan(
            clips: [sourceClip()], silenceRanges: silence,
            totalFrames: 300, fps: 30, autoDelete: true
        )
        XCTAssertEqual(deleted.removedFrameCount, 216)
        XCTAssertEqual(deleted.clips.map(\.timelineFrameCount), [42, 42])
        XCTAssertEqual(deleted.joinFrames, [42])
        XCTAssertNil(SilenceCutEditPlanner.survivingFrame(
            75, removedRanges: deleted.removedRanges
        ))
        XCTAssertEqual(SilenceCutEditPlanner.survivingFrame(
            84, removedRanges: deleted.removedRanges
        ), 42)
        XCTAssertEqual(SilenceCutEditPlanner.playbackFrame(
            afterRemoving: deleted.removedRanges, previousFrame: 100,
            remainingFrames: 84
        ), 58)
        XCTAssertEqual(SilenceCutEditPlanner.playbackFrame(
            afterRemoving: deleted.removedRanges, previousFrame: 75,
            remainingFrames: 84
        ), 42)
        XCTAssertEqual(SilenceCutEditPlanner.playbackFrame(
            afterRemoving: deleted.removedRanges, previousFrame: 275,
            remainingFrames: 84
        ), 83)
        XCTAssertEqual(deleted.clips.map(\.sourceFrameCount).reduce(0, +), 84)
    }

    func testWholeMediaDeletionIsRejectedBeforePublication() {
        XCTAssertThrowsError(try SilenceCutEditPlanner.plan(
            clips: [sourceClip()], silenceRanges: [0..<300],
            totalFrames: 300, fps: 30, autoDelete: true
        )) { error in
            XCTAssertEqual(error as? SilenceCutEditPlannerError, .wouldRemoveAllMedia)
        }
    }
}
