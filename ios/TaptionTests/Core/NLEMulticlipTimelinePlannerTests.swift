import CoreGraphics
import Foundation
import Testing
@testable import Taption

struct NLEMulticlipTimelinePlannerTests {
    @Test func appendsSelectedVideosToTimelineEndInSelectionOrder() {
        let existing = [
            mappedClip(
                id: "clip_0_existing",
                order: 0,
                startFrame: 0,
                endFrame: 300,
                displayName: "Existing.mov"
            )
        ]
        let appended = NLEMulticlipTimelinePlanner.appendedClips(
            after: existing,
            mediaDrafts: [
                .init(
                    sourceURL: URL(fileURLWithPath: "/tmp/Second.mov"),
                    displayName: "Second.mov",
                    duration: 4,
                    fps: 24,
                    sourceSize: CGSize(width: 1280, height: 720)
                ),
                .init(
                    sourceURL: URL(fileURLWithPath: "/tmp/Third.mov"),
                    displayName: "Third.mov",
                    duration: 2,
                    fps: 60,
                    sourceSize: CGSize(width: 1920, height: 1080)
                )
            ],
            timelineFPS: 30
        )

        #expect(appended.map(\.order) == [1, 2])
        #expect(appended.map(\.timelineStartFrame) == [300, 420])
        #expect(appended.map(\.timelineEndFrame) == [420, 480])
        #expect(appended.map(\.timelineStart) == [10, 14])
        #expect(appended.map(\.timelineEnd) == [14, 16])
        #expect(appended.map(\.sourceFrameCount) == [96, 120])
        #expect(appended.map(\.displayName) == ["Second.mov", "Third.mov"])
        #expect(appended[0].id == "clip_1_second")
        #expect(appended[1].id == "clip_2_third")
    }

    @Test func appendingReturnsExistingClipsPlusNewTimelineClips() {
        let existing = [
            mappedClip(
                id: "clip_0_existing",
                order: 0,
                startFrame: 0,
                endFrame: 150,
                displayName: "Existing.mov"
            )
        ]
        let timeline = NLEMulticlipTimelinePlanner.appending(
            mediaDrafts: [
                .init(
                    sourceURL: URL(fileURLWithPath: "/tmp/추가 영상.mp4"),
                    displayName: "추가 영상.mp4",
                    duration: 1,
                    fps: 30
                )
            ],
            to: existing,
            timelineFPS: 30
        )

        #expect(timeline.count == 2)
        #expect(timeline[0].id == "clip_0_existing")
        #expect(timeline[1].timelineStartFrame == 150)
        #expect(timeline[1].timelineEndFrame == 180)
        #expect(timeline[1].id == "clip_1_media")
    }

    @Test func clipTapFocusesClipStartFrameAndTime() throws {
        let clips = [
            mappedClip(id: "clip_a", order: 0, startFrame: 0, endFrame: 300),
            mappedClip(id: "clip_b", order: 1, startFrame: 300, endFrame: 450)
        ]
        let focus = try #require(
            NLEMulticlipTimelinePlanner.focusTarget(
                for: "clip_b",
                in: clips,
                timelineFPS: 30
            )
        )

        #expect(focus.clipID == "clip_b")
        #expect(focus.frame == 300)
        #expect(focus.time == 10)
    }

    @Test func clipNavigationMovesWithinSameTimelineTrackAndClampsAtEdges() {
        let clips = [
            mappedClip(id: "main_a", order: 0, startFrame: 0, endFrame: 300),
            mappedClip(id: "overlay_a", order: 2, startFrame: 150, endFrame: 240, trackID: "overlay", trackOrder: 1),
            mappedClip(id: "main_b", order: 1, startFrame: 300, endFrame: 450)
        ]

        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "main_a",
                direction: .next,
                in: clips
            ) == "main_b"
        )
        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "main_b",
                direction: .next,
                in: clips
            ) == "main_b"
        )
        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "main_b",
                direction: .previous,
                in: clips
            ) == "main_a"
        )
        #expect(
            NLEMulticlipTimelinePlanner.navigationTargetClipID(
                from: "overlay_a",
                direction: .next,
                in: clips
            ) == "overlay_a"
        )
    }
}

private func mappedClip(
    id: String,
    order: Int,
    startFrame: Int,
    endFrame: Int,
    displayName: String = "Clip.mov",
    trackID: String = "video_track_0",
    trackOrder: Int = 0
) -> AISSProjectMappedClip {
    AISSProjectMappedClip(
        id: id,
        timelineTrackID: trackID,
        timelineTrackType: "video",
        timelineTrackOrder: trackOrder,
        order: order,
        kind: .video,
        sourceURL: URL(fileURLWithPath: "/tmp/\(displayName)"),
        displayName: displayName,
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
        sourceFrameCount: max(1, endFrame - startFrame),
        sourceDuration: FrameClockSync.time(for: max(1, endFrame - startFrame), fps: 30),
        fps: 30,
        sourceSize: CGSize(width: 1920, height: 1080)
    )
}
