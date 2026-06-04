import CoreGraphics
import Testing
@testable import Taption

struct TimelinePlayerSyncTests {
    @Test func playerTimeSnapsToSingleFrameClock() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: .zero,
            sourceName: "sync.mp4"
        )

        let synced = TimelinePlayerSync.synchronizedState(from: state, currentTime: 1.516)

        #expect(synced.currentFrame == 45)
        #expect(abs(synced.currentTime - 1.5) < 0.0001)
        #expect(synced.timeText == "00:01 / 00:10")
        #expect(synced.frameText == "F 45 / 300")
    }

    @Test func missingTotalFramesDeriveFromDurationAndFPS() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 0,
            fps: 24,
            resolution: .zero,
            sourceName: "derive.mp4"
        )

        let synced = TimelinePlayerSync.synchronizedState(from: state, currentTime: 2)

        #expect(synced.currentFrame == 48)
        #expect(synced.totalFrames == 96)
        #expect(synced.durationFrameTime == 4)
    }

    @Test func targetFrameClampsAndProducesSameBadgeTextForTimelineAndPlayer() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 10,
            currentFrame: 0,
            totalFrames: 300,
            fps: 30,
            resolution: CGSize(width: 1920, height: 1080),
            sourceName: "badge.mp4"
        )

        let synced = TimelinePlayerSync.synchronizedState(from: state, targetFrame: 900)

        #expect(synced.currentFrame == 300)
        #expect(synced.currentTime == 10)
        #expect(TimelinePlayerSync.accessibilityValue(for: synced) == "00:10 / 00:10 | F 300 / 300")
    }

    @Test func timelineStatePreservesDraggedFrameBeyondVideoEndWhileHoldingLastVideoFrame() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 4,
            currentFrame: 0,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "tail.mp4"
        )

        let synced = TimelinePlayerSync.synchronizedTimelineState(from: state, targetFrame: 180)

        #expect(synced.currentFrame == 180)
        #expect(synced.currentTime == 4)
        #expect(synced.totalFrames == 120)
        #expect(TimelinePlayerSync.accessibilityValue(for: synced) == "00:04 / 00:04 | F 120 / 120")
    }

    @Test func mediaTimeSyncKeepsExtendedTimelineFrameAtMediaEnd() {
        let state = VideoPresentationState(
            currentTime: 4,
            duration: 4,
            currentFrame: 180,
            totalFrames: 120,
            fps: 30,
            resolution: .zero,
            sourceName: "tail.mp4"
        )

        let synced = TimelinePlayerSync.synchronizedState(from: state, currentTime: 4)

        #expect(synced.currentFrame == 180)
        #expect(synced.currentTime == 4)
        #expect(synced.totalFrames == 120)
    }

    @Test func playerTimeDoesNotOverrideActiveScrubPreviewFrameAt29Point97Boundary() {
        let state = VideoPresentationState(
            currentTime: 0,
            duration: 5,
            currentFrame: 29,
            totalFrames: 150,
            fps: 29.97,
            resolution: .zero,
            sourceName: "ntsc.mp4"
        )

        let synced = TimelinePlayerSync.synchronizedState(
            from: state,
            currentTime: 0.9999,
            preservingScrubPreviewFrame: 30
        )

        #expect(synced.currentFrame == 30)
        #expect(abs(synced.currentTime - FrameClockSync.time(for: 30, fps: 29.97)) < 0.000_000_1)
    }
}
