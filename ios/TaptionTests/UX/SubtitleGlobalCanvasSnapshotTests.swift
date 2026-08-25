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
        // Contract 15-1: the same window is published as project frames.
        #expect(snapshot.viewportStartFrame == 23)
        #expect(snapshot.viewportEndFrame == 68)
    }

    // MARK: - Contract 15: frame-domain global overview

    @Test func fitToViewPublishesWholeTimelineAsFrameWindow() {
        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [],
            currentFrame: 45,
            totalFrames: 180,
            fps: 30,
            overlappingSubtitleIDs: [],
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        #expect(snapshot.viewportStartFrame == 0)
        #expect(snapshot.viewportEndFrame == 180)
    }

    @Test func globalPlayheadXIsResolvedFromFrameAloneAtBothDocumentEdges() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 28)
        let totalFrames = 54_000

        for frame in [0, 1, 27_000, 53_999, totalFrames] {
            let x = SubtitleGlobalCanvasFrameGeometry.playheadX(
                playheadFrame: frame,
                canvasBounds: bounds,
                totalFrames: totalFrames
            )
            let delta = SubtitleGlobalCanvasFrameGeometry.playheadDeltaFrames(
                drawnX: x,
                playheadFrame: frame,
                canvasBounds: bounds,
                totalFrames: totalFrames
            )
            #expect(delta == 0)
        }
    }

    /// Regression guard for the measured defect: the shipped fraction path
    /// multiplied the playhead's relative position by the already-inset stroke
    /// rect, displacing the red line by one point at the box edges. On a
    /// 1024 pt mini-map that is 52.7 frames for 30 min @ 30 fps.
    @Test func globalPlayheadNoLongerInheritsViewportBoxStrokeInset() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 28)
        let totalFrames = 54_000
        let box = SubtitleGlobalCanvasFrameGeometry.viewportBox(
            startFrame: 0,
            endFrame: totalFrames,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )

        // The stroke path is inset so the painted band stays inside the canvas.
        #expect(box.pathRect.minX == 1)
        #expect(box.pathRect.maxX == 1_023)
        // The painted band's outer edges remain frame-exact.
        #expect(box.paintedMinX == 0)
        #expect(box.paintedMaxX == 1_024)

        let headX = SubtitleGlobalCanvasFrameGeometry.playheadX(
            playheadFrame: 0,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )
        let tailX = SubtitleGlobalCanvasFrameGeometry.playheadX(
            playheadFrame: totalFrames,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )
        #expect(headX == 0)
        #expect(tailX == 1_024)
        // The pre-fix formula landed on the inset rect instead.
        #expect(headX != box.pathRect.minX)
        #expect(tailX != box.pathRect.maxX)

        let legacyHeadDelta = SubtitleGlobalCanvasFrameGeometry.playheadDeltaFrames(
            drawnX: box.pathRect.minX,
            playheadFrame: 0,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )
        #expect(legacyHeadDelta == 53)
    }

    @Test func globalViewportBoxRoundTripsToPublishedFrameWindow() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 28)
        let totalFrames = 54_000
        let startFrame = 12_000
        let endFrame = 21_000
        let box = SubtitleGlobalCanvasFrameGeometry.viewportBox(
            startFrame: startFrame,
            endFrame: endFrame,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )

        #expect(!box.isMinimumWidthClamped)
        #expect(
            SubtitleGlobalCanvasFrameGeometry.viewportBoxDeltaFrames(
                box: box,
                startFrame: startFrame,
                endFrame: endFrame,
                canvasBounds: bounds,
                totalFrames: totalFrames
            ) == 0
        )
    }

    @Test func subPixelViewportBoxSeparatesFrameExactStrokeFromVisibilityFloor() {
        let bounds = CGRect(x: 0, y: 0, width: 1_024, height: 28)
        let totalFrames = 54_000
        let startFrame = 27_000
        let endFrame = 27_010
        let box = SubtitleGlobalCanvasFrameGeometry.viewportBox(
            startFrame: startFrame,
            endFrame: endFrame,
            canvasBounds: bounds,
            totalFrames: totalFrames
        )

        #expect(box.isMinimumWidthClamped)
        #expect(box.pathRect.width == 0)
        #expect(abs(box.paintedMinX - box.baseMinX) < 0.000_001)
        #expect(abs(box.paintedMaxX - box.baseMaxX) < 0.000_001)
        #expect(
            SubtitleGlobalCanvasFrameGeometry.viewportBoxDeltaFrames(
                box: box,
                startFrame: startFrame,
                endFrame: endFrame,
                canvasBounds: bounds,
                totalFrames: totalFrames
            ) == 0
        )
        // The separate cosmetic floor does not move the playhead or the frame-
        // exact stroke endpoints.
        #expect(
            SubtitleGlobalCanvasFrameGeometry.playheadDeltaFrames(
                drawnX: SubtitleGlobalCanvasFrameGeometry.playheadX(
                    playheadFrame: 27_005,
                    canvasBounds: bounds,
                    totalFrames: totalFrames
                ),
                playheadFrame: 27_005,
                canvasBounds: bounds,
                totalFrames: totalFrames
            ) == 0
        )
    }

    @Test func unitPositionRoundTripKeepsPinchProjectionInFrameDomain() {
        let totalFrames = 216_000

        for frame in [0, 1, 108_000, 215_999, totalFrames] {
            let position = SubtitleGlobalCanvasFrameGeometry.unitPosition(
                forFrame: frame,
                totalFrames: totalFrames
            )
            #expect(
                SubtitleGlobalCanvasFrameGeometry.frame(
                    atUnitPosition: position,
                    totalFrames: totalFrames
                ) == frame
            )
        }
    }

    @Test func frameSyncDiagnosticSamplesHealthyPathAndSurfacesViolationsSooner() {
        #expect(
            SubtitleGlobalCanvasFrameSyncDiagnosticPolicy.shouldLog(
                isViolation: false,
                now: 100,
                lastLoggedAt: nil
            )
        )
        #expect(
            !SubtitleGlobalCanvasFrameSyncDiagnosticPolicy.shouldLog(
                isViolation: false,
                now: 100.5,
                lastLoggedAt: 100
            )
        )
        #expect(
            SubtitleGlobalCanvasFrameSyncDiagnosticPolicy.shouldLog(
                isViolation: false,
                now: 101,
                lastLoggedAt: 100
            )
        )
        #expect(
            SubtitleGlobalCanvasFrameSyncDiagnosticPolicy.shouldLog(
                isViolation: true,
                now: 100.25,
                lastLoggedAt: 100
            )
        )
        #expect(
            !SubtitleGlobalCanvasFrameSyncDiagnosticPolicy.shouldLog(
                isViolation: true,
                now: 100.1,
                lastLoggedAt: 100
            )
        )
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

    @Test func singleClipSnapshotFillsTheWholeClipLane() {
        let clips = [
            makeClip(id: "clip_only", order: 0, startFrame: 12, endFrame: 138)
        ]

        let snapshot = SubtitleGlobalCanvasSnapshot.make(
            subtitles: [],
            currentFrame: 60,
            totalFrames: 150,
            fps: 30,
            overlappingSubtitleIDs: [],
            nleTimelineClips: clips,
            selectedNLEClipID: "clip_only",
            zoomState: TimelineZoomState(),
            viewportState: TimelineViewportState(),
            viewportWidth: 900,
            followsPlaybackCentered: false
        )

        #expect(snapshot.clipOverlays.count == 1)
        #expect(snapshot.clipOverlays[0].startFrame == 0)
        #expect(snapshot.clipOverlays[0].endFrame == 150)
        #expect(snapshot.clipOverlays[0].startFraction == 0)
        #expect(snapshot.clipOverlays[0].endFraction == 1)
        #expect(snapshot.clipOverlays[0].isSelected)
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
