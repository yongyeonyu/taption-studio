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

    @Test func multiclipSnapshotActivatesPlayheadClipOverlay() {
        let clips = [
            makeClip(id: "clip_0_first", order: 0, startFrame: 0, endFrame: 90),
            makeClip(id: "clip_1_second", order: 1, startFrame: 90, endFrame: 150)
        ]

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [],
            currentFrame: 120,
            totalFrames: 150,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips,
            selectedNLEClipID: "clip_0_first",
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        #expect(snapshot.clipOverlays.map(\.id) == ["clip_0_first", "clip_1_second"])
        #expect(snapshot.clipOverlays.map(\.isSelected) == [false, true])
        #expect(snapshot.clipOverlays[0].startFraction == 0)
        #expect(snapshot.clipOverlays[0].endFraction == 0.6)
        #expect(snapshot.clipOverlays[1].startFraction == 0.6)
        #expect(snapshot.clipOverlays[1].endFraction == 1)
    }

    @Test func playbackClipOverlayDoesNotFallbackToStaleSelectionInGap() {
        let clips = [
            makeClip(id: "clip_0_first", order: 0, startFrame: 0, endFrame: 90),
            makeClip(id: "clip_1_second", order: 1, startFrame: 120, endFrame: 180)
        ]

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [],
            currentFrame: 105,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips,
            selectedNLEClipID: "clip_0_first",
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: true
        )

        #expect(snapshot.clipOverlays.map(\.isSelected) == [false, false])
    }

    @Test func playbackClipOverlayFollowsPlayheadClipOverStaleSelection() {
        let clips = [
            makeClip(id: "clip_0_first", order: 0, startFrame: 0, endFrame: 90),
            makeClip(id: "clip_1_second", order: 1, startFrame: 90, endFrame: 180)
        ]

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [],
            currentFrame: 120,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips,
            selectedNLEClipID: "clip_0_first",
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: true
        )

        #expect(snapshot.playheadFrame == 120)
        #expect(snapshot.clipOverlays.map(\.isSelected) == [false, true])
    }

    @Test @MainActor func geometryCacheReusesSubtitleAndClipGeometryAcrossPlayheadFrames() {
        let cache = SubtitleGlobalCanvasSnapshotGeometryCacheOwner()
        let subtitle = SubtitleSegment(index: 1, start: 0, end: 3, text: "A")
        let clips = [
            makeClip(id: "clip_0_first", order: 0, startFrame: 0, endFrame: 90),
            makeClip(id: "clip_1_second", order: 1, startFrame: 90, endFrame: 180)
        ]

        let firstGeometry = cache.geometry(
            subtitles: [subtitle],
            subtitlesRevision: 4,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips
        )
        let firstSnapshot = SubtitleGlobalCanvasSnapshot.make(
            geometry: firstGeometry,
            currentFrame: 30,
            selectedNLEClipID: "clip_0_first",
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -450),
            viewportWidth: 900,
            followsPlaybackCentered: true
        )
        // Same subtitlesRevision (and identical clip/frame signature) → the O(1)
        // hot path must serve the cached geometry without a rebuild.
        let secondGeometry = cache.geometry(
            subtitles: [subtitle],
            subtitlesRevision: 4,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips
        )
        let secondSnapshot = SubtitleGlobalCanvasSnapshot.make(
            geometry: secondGeometry,
            currentFrame: 120,
            selectedNLEClipID: "clip_0_first",
            zoomState: TimelineZoomState(scale: 4),
            viewportState: TimelineViewportState(contentOffsetX: -450),
            viewportWidth: 900,
            followsPlaybackCentered: true
        )

        #expect(firstGeometry == secondGeometry)
        #expect(firstSnapshot.segments == secondSnapshot.segments)
        #expect(firstSnapshot.playheadFrame == 30)
        #expect(secondSnapshot.playheadFrame == 120)
        #expect(firstSnapshot.viewportStartFraction != secondSnapshot.viewportStartFraction)
        #expect(firstSnapshot.clipOverlays.map(\.isSelected) == [true, false])
        #expect(secondSnapshot.clipOverlays.map(\.isSelected) == [false, true])
        #expect(cache.rebuildCount == 1)
        #expect(cache.hitCount == 1)
    }

    @Test @MainActor func geometryCacheRebuildsWhenSubtitleOrClipGeometryChanges() {
        let cache = SubtitleGlobalCanvasSnapshotGeometryCacheOwner()
        let subtitleID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-000000000001")!
        let subtitle = SubtitleSegment(id: subtitleID, index: 1, start: 0, end: 3, text: "A")
        let movedSubtitle = SubtitleSegment(id: subtitleID, index: 1, start: 1, end: 4, text: "A")
        let clips = [
            makeClip(id: "clip_0_first", order: 0, startFrame: 0, endFrame: 90),
            makeClip(id: "clip_1_second", order: 1, startFrame: 90, endFrame: 180)
        ]
        let trimmedClips = [
            makeClip(id: "clip_0_first", order: 0, startFrame: 0, endFrame: 60),
            makeClip(id: "clip_1_second", order: 1, startFrame: 90, endFrame: 180)
        ]

        _ = cache.geometry(
            subtitles: [subtitle],
            subtitlesRevision: 1,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips
        )
        // Subtitle geometry moved → the document bumps subtitlesRevision, which is
        // the sole signal that invalidates the cache (content is no longer hashed).
        _ = cache.geometry(
            subtitles: [movedSubtitle],
            subtitlesRevision: 2,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips
        )
        // Subtitles unchanged (same revision) but clips trimmed → still rebuilds,
        // because clip geometry stays part of the signature.
        let rebuiltForClip = cache.geometry(
            subtitles: [movedSubtitle],
            subtitlesRevision: 2,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: trimmedClips
        )
        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            geometry: rebuiltForClip,
            currentFrame: 30,
            selectedNLEClipID: nil,
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        #expect(snapshot.clipOverlays[0].endFrame == 60)
        #expect(cache.rebuildCount == 3)
        #expect(cache.hitCount == 0)
    }

    @Test @MainActor func geometryCacheKeysOnRevisionNotSubtitleContent() {
        // Locks the v351 optimization contract: the cache invalidates on
        // subtitlesRevision alone and never re-hashes subtitle content on the hot
        // path. A stale revision paired with changed content is a cache HIT that
        // returns the previously built geometry; only a revision bump rebuilds.
        let cache = SubtitleGlobalCanvasSnapshotGeometryCacheOwner()
        let subtitleID = UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-000000000010")!
        let subtitle = SubtitleSegment(id: subtitleID, index: 1, start: 0, end: 3, text: "A")
        let movedSubtitle = SubtitleSegment(id: subtitleID, index: 1, start: 1, end: 4, text: "A")

        let firstGeometry = cache.geometry(
            subtitles: [subtitle],
            subtitlesRevision: 7,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: []
        )
        // Same revision, different content → HIT: returns the cached geometry,
        // proving the hot path skipped the O(N) content hash.
        let staleGeometry = cache.geometry(
            subtitles: [movedSubtitle],
            subtitlesRevision: 7,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: []
        )
        #expect(firstGeometry == staleGeometry)
        #expect(cache.rebuildCount == 1)
        #expect(cache.hitCount == 1)

        // Bumped revision → REBUILD, and now the moved geometry is reflected.
        let refreshedGeometry = cache.geometry(
            subtitles: [movedSubtitle],
            subtitlesRevision: 8,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: []
        )
        #expect(refreshedGeometry != firstGeometry)
        #expect(cache.rebuildCount == 2)
        #expect(cache.hitCount == 1)
    }
}

private struct LaneMarker: Equatable {
    let id: UUID
    let lane: SubtitleGlobalCanvasLane
}

private func makeClip(
    id: String,
    order: Int,
    startFrame: Int,
    endFrame: Int
) -> AISSProjectMappedClip {
    AISSProjectMappedClip(
        id: id,
        order: order,
        kind: .video,
        sourceURL: nil,
        displayName: "\(id).mp4",
        timelineStartFrame: startFrame,
        timelineEndFrame: endFrame,
        timelineStart: FrameClockSync.time(for: startFrame, fps: 30),
        timelineEnd: FrameClockSync.time(for: endFrame, fps: 30),
        sourceFrameCount: max(0, endFrame - startFrame),
        sourceDuration: FrameClockSync.time(for: max(0, endFrame - startFrame), fps: 30),
        fps: 30,
        sourceSize: CGSize(width: 1920, height: 1080)
    )
}
