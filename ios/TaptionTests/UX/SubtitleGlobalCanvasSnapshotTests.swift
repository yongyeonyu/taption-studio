import CoreGraphics
import Testing
@testable import Taption

struct SubtitleGlobalCanvasSnapshotTests {
    @Test func snapshotSeparatesSilenceAndSubtitleLanesInFrameFractions() {
        let silence = SubtitleTimelineRows.silenceSegment(
            startFrame: 0,
            endFrame: 30,
            fps: 30,
            index: 1
        )
        let subtitle = SubtitleSegment(index: 2, start: 1, end: 3, text: "Hello")

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [subtitle, silence],
            currentFrame: 45,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        #expect(snapshot.totalFrames == 180)
        #expect(snapshot.playheadFrame == 45)
        #expect(snapshot.playheadFraction == 0.25)
        #expect(snapshot.viewportStartFraction == 0)
        #expect(snapshot.viewportEndFraction == 1)
        #expect(snapshot.segments.map(\.lane) == [.silence, .subtitle])
        #expect(snapshot.segments[0].startFrame == 0)
        #expect(snapshot.segments[0].endFrame == 30)
        #expect(snapshot.segments[0].startFraction == 0)
        #expect(snapshot.segments[0].endFraction == 1.0 / 6.0)
        #expect(snapshot.segments[1].startFrame == 30)
        #expect(snapshot.segments[1].endFrame == 90)
    }

    @Test func zoomedViewportFractionsFollowManualPanOffset() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 6, text: "Wide")
        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [subtitle],
            currentFrame: 45,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -450),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        #expect(snapshot.viewportStartFraction == 0.125)
        #expect(snapshot.viewportEndFraction == 0.375)
    }

    @Test func playbackPreviewFrameIgnoresStaleNavigationFocus() {
        let frame = SubtitleGlobalCanvasSnapshot.previewFrame(
            navigationFocusFrame: 45,
            currentFrame: 90,
            totalFrames: 180,
            followsPlaybackCentered: true
        )

        #expect(frame == 90)
    }

    @Test func playbackViewportFractionsMoveWithCurrentFrame() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 6, text: "Wide")
        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [subtitle],
            currentFrame: 90,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -450),
            viewportWidth: 900,
            followsPlaybackCentered: true
        )

        #expect(snapshot.viewportStartFraction == 0.375)
        #expect(snapshot.viewportEndFraction == 0.625)
    }

    @Test func trustedTotalFramesSkipsSubtitleDurationInference() {
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 10, text: "Long")
        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [subtitle],
            currentFrame: 15,
            totalFrames: 30,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 300,
            followsPlaybackCentered: false,
            trustsRequestedTotalFrames: true
        )

        #expect(snapshot.totalFrames == 30)
        #expect(snapshot.segments.first?.endFrame == 30)
    }

    @Test func segmentCacheInvalidatesWhenRenderFingerprintChanges() {
        let cache = SubtitleGlobalCanvasSegmentCache()
        let id = UUID()
        let first = SubtitleSegment(id: id, index: 1, start: 0, end: 1, text: "One")
        let second = SubtitleSegment(id: id, index: 1, start: 0, end: 2, text: "One")

        _ = cache.segmentLanes(
            subtitles: [first],
            renderFingerprint: 1,
            totalFrames: 90,
            fps: 30,
            overlappingSubtitleIDs: []
        )
        let lanes = cache.segmentLanes(
            subtitles: [second],
            renderFingerprint: 2,
            totalFrames: 90,
            fps: 30,
            overlappingSubtitleIDs: []
        )

        #expect(lanes.allSegments.first?.endFrame == 60)
    }

    @Test func globalCanvasSeekMapsViewportXToFrame() {
        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [],
            currentFrame: 0,
            totalFrames: 240,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 480,
            followsPlaybackCentered: false
        )

        #expect(snapshot.frame(atViewportX: 240, width: 480) == 120)
        #expect(snapshot.frame(atViewportX: -50, width: 480) == 0)
        #expect(snapshot.frame(atViewportX: 700, width: 480) == 240)
    }

    @Test func overlapFlagsOnlyCulpritSubtitleSegmentsInGlobalCanvasSnapshot() {
        let shortError = SubtitleSegment(index: 1, start: 73.0, end: 75.0, text: "Ah")
        let longError = SubtitleSegment(index: 2, start: 73.0, end: 104.0, text: "Menu")
        let coveredClean = SubtitleSegment(index: 3, start: 75.0, end: 77.0, text: "Put it in the kickboard")
        let laterClean = SubtitleSegment(index: 4, start: 77.0, end: 79.0, text: "This is 100 won")
        let subtitles = [shortError, longError, coveredClean, laterClean]
        let overlapping = SubtitleTimelineRows.overlappingSegmentIDs(for: subtitles, fps: 30)

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: subtitles,
            currentFrame: 0,
            totalFrames: 2400,
            fps: 30,
            overlappingSubtitleIDs: overlapping,
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 480,
            followsPlaybackCentered: false
        )

        let highlightedIDs = Set(snapshot.segments.filter(\.isOverlapping).map(\.subtitleID))
        #expect(highlightedIDs == Set([shortError.id, longError.id]))
        #expect(snapshot.overlapCount == 2)
        #expect(!highlightedIDs.contains(coveredClean.id))
        #expect(!highlightedIDs.contains(laterClean.id))
    }

    @Test func snapshotPrepartionsSplitLaneBucketsWithoutRepeatedFiltering() {
        let unsorted = [
            SubtitleSegment(index: 10, start: 6.0, end: 8.0, text: "B"),
            SubtitleSegment(index: 1, start: 0.0, end: 1.0, text: "", isGap: true),
            SubtitleSegment(index: 5, start: 2.0, end: 4.0, text: "A")
        ]

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: unsorted,
            currentFrame: 3,
            totalFrames: 240,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        let expectedOrder = [
            LaneMarker(id: unsorted[1].id, lane: .silence),
            LaneMarker(id: unsorted[2].id, lane: .subtitle),
            LaneMarker(id: unsorted[0].id, lane: .subtitle)
        ]

        let observedOrder = snapshot.segments.map { LaneMarker(id: $0.subtitleID, lane: $0.lane) }

        #expect(observedOrder == expectedOrder)
        #expect(snapshot.silenceSegments.map(\.subtitleID) == [unsorted[1].id])
        #expect(snapshot.subtitleSegments.map(\.subtitleID) == [unsorted[2].id, unsorted[0].id])
        #expect(snapshot.overlapCount == 0)
        #expect(snapshot.silenceSegments.allSatisfy { $0.lane == .silence })
        #expect(snapshot.subtitleSegments.allSatisfy { $0.lane == .subtitle })
    }

    @MainActor
    @Test func globalCanvasPrimitiveFactoryBuildsLanesSegmentsViewportAndPlayhead() throws {
        let restoredID = UUID()
        let snapshot = SubtitleGlobalCanvasSnapshot(
            totalFrames: 120,
            playheadFrame: 30,
            playheadFraction: 0.25,
            viewportStartFraction: 0.125,
            viewportEndFraction: 0.625,
            silenceSegments: [
                SubtitleGlobalCanvasSegment(
                    id: "silence",
                    subtitleID: UUID(),
                    lane: .silence,
                    isOverlapping: false,
                    startFrame: 0,
                    endFrame: 12,
                    startFraction: 0,
                    endFraction: 0.1
                )
            ],
            subtitleSegments: [
                SubtitleGlobalCanvasSegment(
                    id: "subtitle",
                    subtitleID: restoredID,
                    lane: .subtitle,
                    isOverlapping: true,
                    startFrame: 24,
                    endFrame: 48,
                    startFraction: 0.2,
                    endFraction: 0.4
                )
            ],
            overlapCount: 1,
            segments: []
        )

        let primitives = SubtitleGlobalCanvasPrimitiveFactory.rectPrimitives(
            snapshot: snapshot,
            rect: CGRect(x: 0, y: 0, width: 200, height: 40),
            showsPlayheadIndicator: true,
            restoredLastEditedSubtitleID: restoredID,
            editorInterfaceSettings: EditorInterfaceSettings()
        )

        #expect(primitives.first?.role == .globalCanvasBackground)
        let silence = try #require(primitives.first { $0.role == .globalCanvasSilenceSegment })
        #expect(silence.rect == CGRect(x: 0, y: 15, width: 20, height: 8.5))

        let subtitle = try #require(primitives.first { $0.role == .globalCanvasSubtitleSegment })
        #expect(subtitle.rect == CGRect(x: 40, y: 28.5, width: 40, height: 8.5))

        #expect(primitives.contains { $0.role == .globalCanvasRestoredMarker })
        #expect(primitives.filter { $0.role == .globalCanvasViewportStroke }.count == 4)

        let playhead = try #require(primitives.first { $0.role == .globalCanvasPlayhead })
        #expect(playhead.rect == CGRect(x: 49.75, y: 2, width: 1.5, height: 35))
    }
}

private struct LaneMarker: Equatable {
    let id: UUID
    let lane: SubtitleGlobalCanvasLane
}
