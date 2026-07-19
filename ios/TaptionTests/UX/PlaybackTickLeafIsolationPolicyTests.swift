import XCTest
@testable import Taption

final class PlaybackTickLeafIsolationPolicyTests: XCTestCase {
    // MARK: - clipHighlightUpdateFrame

    func testSingleClipTimelinePublishesFirstTickOnly() {
        let clips = [makeClip(id: "clip_1", startFrame: 0, endFrame: 300)]
        var previousClipID: String? = nil

        let first = PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
            clampedFrame: 10,
            clips: clips,
            previousClipID: &previousClipID,
            hasStoredFrame: false
        )
        XCTAssertEqual(first, 10)

        for frame in 11...40 {
            let update = PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: frame,
                clips: clips,
                previousClipID: &previousClipID,
                hasStoredFrame: true
            )
            XCTAssertNil(update, "single-clip timeline must stay quiet after the first tick (frame \(frame))")
        }
    }

    func testMulticlipPublishesOnlyAtClipCrossing() {
        let clips = [
            makeClip(id: "clip_1", startFrame: 0, endFrame: 100),
            makeClip(id: "clip_2", startFrame: 100, endFrame: 200)
        ]
        var previousClipID: String? = nil

        XCTAssertEqual(
            PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: 5,
                clips: clips,
                previousClipID: &previousClipID,
                hasStoredFrame: false
            ),
            5
        )

        // Ticks inside the same clip must not request an update.
        for frame in stride(from: 10, through: 95, by: 5) {
            XCTAssertNil(
                PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                    clampedFrame: frame,
                    clips: clips,
                    previousClipID: &previousClipID,
                    hasStoredFrame: true
                ),
                "frame \(frame) is still inside clip_1"
            )
        }

        // Crossing into clip_2 must request an update.
        XCTAssertEqual(
            PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: 110,
                clips: clips,
                previousClipID: &previousClipID,
                hasStoredFrame: true
            ),
            110
        )
        XCTAssertEqual(previousClipID, "clip_2")
    }

    func testPrebuiltClipIndexHotPathPublishesOnlyAtCrossings() {
        let clips = [
            makeClip(id: "clip_1", startFrame: 0, endFrame: 100),
            makeClip(id: "clip_2", startFrame: 100, endFrame: 200)
        ]
        let index = NLEMulticlipTimelinePlanner.SyncedClipIndex(clips: clips)
        var previousClipID: String?

        XCTAssertEqual(
            PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: 5,
                clipIndex: index,
                sourceClipCount: clips.count,
                previousClipID: &previousClipID,
                hasStoredFrame: false
            ),
            5
        )
        XCTAssertNil(
            PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: 95,
                clipIndex: index,
                sourceClipCount: clips.count,
                previousClipID: &previousClipID,
                hasStoredFrame: true
            )
        )
        XCTAssertEqual(
            PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: 100,
                clipIndex: index,
                sourceClipCount: clips.count,
                previousClipID: &previousClipID,
                hasStoredFrame: true
            ),
            100
        )
    }

    func testClearedStoredFrameForcesRepublishAfterReset() {
        let clips = [
            makeClip(id: "clip_1", startFrame: 0, endFrame: 100),
            makeClip(id: "clip_2", startFrame: 100, endFrame: 200)
        ]
        var previousClipID: String? = nil
        _ = PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
            clampedFrame: 50,
            clips: clips,
            previousClipID: &previousClipID,
            hasStoredFrame: false
        )
        // Simulate livePlaybackFrame being cleared (pause/seek) while the
        // scratch clip id survives: the next tick must still republish.
        XCTAssertEqual(
            PlaybackTickLeafIsolationPolicy.clipHighlightUpdateFrame(
                clampedFrame: 55,
                clips: clips,
                previousClipID: &previousClipID,
                hasStoredFrame: false
            ),
            55
        )
    }

    // MARK: - globalCanvasMarkerBucket

    func testMarkerBucketChangesOnlyPerDevicePixel() {
        // 1000 px wide @2x over 100_000 frames: one device pixel spans 50 frames.
        let totalFrames = 100_000
        let width: CGFloat = 1000
        let scale: CGFloat = 2

        let bucketA = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
            frame: 0, totalFrames: totalFrames, viewportWidth: width, displayScale: scale
        )
        let bucketB = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
            frame: 49, totalFrames: totalFrames, viewportWidth: width, displayScale: scale
        )
        let bucketC = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
            frame: 50, totalFrames: totalFrames, viewportWidth: width, displayScale: scale
        )
        XCTAssertEqual(bucketA, bucketB, "frames within the same device pixel share a bucket")
        XCTAssertNotEqual(bucketB, bucketC, "crossing a device pixel must change the bucket")
    }

    func testMarkerBucketIsMonotonicAndClamped() {
        let totalFrames = 300
        let width: CGFloat = 320
        var lastBucket = Int.min
        for frame in stride(from: 0, through: totalFrames, by: 10) {
            let bucket = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
                frame: frame, totalFrames: totalFrames, viewportWidth: width, displayScale: 3
            )
            XCTAssertGreaterThanOrEqual(bucket, lastBucket)
            lastBucket = bucket
        }
        // Out-of-range and degenerate inputs must not trap.
        XCTAssertEqual(
            PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
                frame: -5, totalFrames: totalFrames, viewportWidth: width, displayScale: 3
            ),
            0
        )
        _ = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
            frame: 10, totalFrames: 0, viewportWidth: 0, displayScale: 0
        )
        _ = PlaybackTickLeafIsolationPolicy.globalCanvasMarkerBucket(
            frame: 10, totalFrames: 10, viewportWidth: .infinity, displayScale: .nan
        )
    }

    func testDefaultIsEnabled() {
        XCTAssertTrue(PlaybackTickLeafIsolationPolicy.defaultIsEnabled)
        XCTAssertTrue(PlaybackTickLeafIsolationPolicy.isEnabled)
    }

    // MARK: - Fixtures

    private func makeClip(id: String, startFrame: Int, endFrame: Int) -> AISSProjectMappedClip {
        AISSProjectMappedClip(
            id: id,
            order: startFrame,
            kind: .video,
            sourceURL: URL(fileURLWithPath: "/tmp/\(id).mp4"),
            displayName: id,
            timelineStartFrame: startFrame,
            timelineEndFrame: endFrame,
            timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
            timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
            sourceFrameCount: endFrame - startFrame,
            sourceDuration: FrameClockSync.time(for: endFrame - startFrame, fps: 30),
            fps: 30,
            sourceSize: nil
        )
    }
}
