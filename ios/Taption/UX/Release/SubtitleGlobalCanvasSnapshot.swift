import CoreGraphics
import Combine
import Foundation

enum SubtitleGlobalCanvasLane: String, Equatable, Sendable {
    case silence
    case subtitle
}

struct SubtitleGlobalCanvasSegment: Identifiable, Equatable, Sendable {
    let id: String
    let subtitleID: UUID
    let lane: SubtitleGlobalCanvasLane
    let isOverlapping: Bool
    let startFrame: Int
    let endFrame: Int
    let startFraction: Double
    let endFraction: Double
}

struct SubtitleGlobalCanvasClipOverlay: Identifiable, Equatable, Sendable {
    let id: String
    let startFrame: Int
    let endFrame: Int
    let startFraction: Double
    let endFraction: Double
    let isSelected: Bool
}

struct SubtitleGlobalCanvasGeometry: Equatable, Sendable {
    let totalFrames: Int
    let silenceSegments: [SubtitleGlobalCanvasSegment]
    let subtitleSegments: [SubtitleGlobalCanvasSegment]
    let overlapCount: Int
    let segments: [SubtitleGlobalCanvasSegment]
    fileprivate let clipOverlays: [SubtitleGlobalCanvasClipOverlayGeometry]
}

fileprivate struct SubtitleGlobalCanvasClipOverlayGeometry: Identifiable, Equatable, Sendable {
    let id: String
    let startFrame: Int
    let endFrame: Int
    let startFraction: Double
    let endFraction: Double
}

struct SubtitleGlobalCanvasSnapshot: Equatable, Sendable {
    let totalFrames: Int
    let playheadFrame: Int
    let playheadFraction: Double
    let viewportStartFraction: Double
    let viewportEndFraction: Double
    let silenceSegments: [SubtitleGlobalCanvasSegment]
    let subtitleSegments: [SubtitleGlobalCanvasSegment]
    let overlapCount: Int
    let segments: [SubtitleGlobalCanvasSegment]
    let clipOverlays: [SubtitleGlobalCanvasClipOverlay]

    static func previewFrame(
        navigationFocusFrame: Int?,
        currentFrame: Int,
        totalFrames: Int,
        followsPlaybackCentered: Bool
    ) -> Int {
        let frame = followsPlaybackCentered
            ? currentFrame
            : navigationFocusFrame ?? currentFrame
        return FrameClockSync.clampedFrame(frame, totalFrames: max(totalFrames, 1))
    }

    static func make(
        subtitles: [SubtitleSegment],
        currentFrame: Int,
        totalFrames requestedTotalFrames: Int,
        fps: Double,
        overlappingSubtitleIDs: Set<UUID>,
        nleTimelineClips: [AISSProjectMappedClip] = [],
        selectedNLEClipID: String? = nil,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        viewportWidth: CGFloat,
        followsPlaybackCentered: Bool
    ) -> SubtitleGlobalCanvasSnapshot {
        let geometry = makeGeometry(
            subtitles: subtitles,
            totalFrames: requestedTotalFrames,
            fps: fps,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            nleTimelineClips: nleTimelineClips
        )
        return make(
            geometry: geometry,
            currentFrame: currentFrame,
            selectedNLEClipID: selectedNLEClipID,
            zoomState: zoomState,
            viewportState: viewportState,
            viewportWidth: viewportWidth,
            followsPlaybackCentered: followsPlaybackCentered
        )
    }

    static func makeGeometry(
        subtitles: [SubtitleSegment],
        totalFrames requestedTotalFrames: Int,
        fps: Double,
        overlappingSubtitleIDs: Set<UUID>,
        nleTimelineClips: [AISSProjectMappedClip] = []
    ) -> SubtitleGlobalCanvasGeometry {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let inferredTotalFrames = FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        let inferredClipTotalFrames = nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        let totalFrames = max(1, requestedTotalFrames, inferredTotalFrames, inferredClipTotalFrames)
        let built = segmentsByLane(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            overlappingSubtitleIDs: overlappingSubtitleIDs
        )
        let clipOverlayGeometry = clipOverlayGeometry(
            from: nleTimelineClips,
            totalFrames: totalFrames
        )
        return SubtitleGlobalCanvasGeometry(
            totalFrames: totalFrames,
            silenceSegments: built.silenceSegments,
            subtitleSegments: built.subtitleSegments,
            overlapCount: built.overlapCount,
            segments: built.allSegments,
            clipOverlays: clipOverlayGeometry
        )
    }

    static func make(
        geometry: SubtitleGlobalCanvasGeometry,
        currentFrame: Int,
        selectedNLEClipID: String?,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        viewportWidth: CGFloat,
        followsPlaybackCentered: Bool
    ) -> SubtitleGlobalCanvasSnapshot {
        let totalFrames = geometry.totalFrames
        let playheadFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: totalFrames)
        let viewportFractions = visibleViewportFractions(
            currentFrame: playheadFrame,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            viewportWidth: viewportWidth,
            followsPlaybackCentered: followsPlaybackCentered
        )
        let playheadClipID = syncedClipID(
            at: playheadFrame,
            in: geometry.clipOverlays
        )
        let activeClipID = followsPlaybackCentered
            ? playheadClipID
            : playheadClipID ?? selectedNLEClipID
        let clipOverlays = clipOverlays(from: geometry.clipOverlays, activeClipID: activeClipID)
        return SubtitleGlobalCanvasSnapshot(
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            playheadFraction: fraction(for: playheadFrame, totalFrames: totalFrames),
            viewportStartFraction: viewportFractions.start,
            viewportEndFraction: viewportFractions.end,
            silenceSegments: geometry.silenceSegments,
            subtitleSegments: geometry.subtitleSegments,
            overlapCount: geometry.overlapCount,
            segments: geometry.segments,
            clipOverlays: clipOverlays
        )
    }

    func frame(atViewportX x: CGFloat, width: CGFloat) -> Int {
        NLEDragSkimmingPolicy.globalCanvasOverviewFrame(
            atCanvasX: x,
            canvasWidth: width,
            totalFrames: totalFrames
        )
    }

    private static func visibleViewportFractions(
        currentFrame: Int,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        viewportWidth: CGFloat,
        followsPlaybackCentered: Bool
    ) -> (start: Double, end: Double) {
        let safeViewportWidth = max(1, viewportWidth)
        let contentWidth = zoomState.contentWidth(fitting: safeViewportWidth)
        guard !zoomState.isFitToView, contentWidth > safeViewportWidth else {
            return (0, 1)
        }

        let playheadContentX = contentWidth * CGFloat(currentFrame) / CGFloat(max(1, totalFrames))
        let offset: CGFloat
        if followsPlaybackCentered {
            offset = TimelineViewportState.centeredPlaybackContentOffset(
                viewportWidth: safeViewportWidth,
                contentWidth: contentWidth,
                playheadContentX: playheadContentX
            )
        } else {
            offset = TimelineViewportState.resolvedContentOffset(
                viewportWidth: safeViewportWidth,
                contentWidth: contentWidth,
                requestedContentOffsetX: viewportState.contentOffsetX,
                playheadContentX: playheadContentX,
                keepsPlayheadVisible: true
            )
        }

        let left = max(0, min(contentWidth, -offset))
        let right = max(left, min(contentWidth, left + safeViewportWidth))
        return (
            start: max(0, min(1, Double(left / contentWidth))),
            end: max(0, min(1, Double(right / contentWidth)))
        )
    }

    private static func segmentsByLane(
        from subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        overlappingSubtitleIDs: Set<UUID>
    ) -> (
        allSegments: [SubtitleGlobalCanvasSegment],
        silenceSegments: [SubtitleGlobalCanvasSegment],
        subtitleSegments: [SubtitleGlobalCanvasSegment],
        overlapCount: Int
    ) {
        let orderedSubtitles = orderedSubtitles(for: subtitles)
        var allSegments: [SubtitleGlobalCanvasSegment] = []
        allSegments.reserveCapacity(orderedSubtitles.count)
        var silenceSegments: [SubtitleGlobalCanvasSegment] = []
        silenceSegments.reserveCapacity(orderedSubtitles.count / 2)
        var subtitleSegments: [SubtitleGlobalCanvasSegment] = []
        subtitleSegments.reserveCapacity((orderedSubtitles.count + 1) / 2)
        var overlapCount = 0

        for segment in orderedSubtitles {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            let startFrame = FrameClockSync.clampedFrame(range.lowerBound, totalFrames: totalFrames)
            let endFrame = FrameClockSync.clampedFrame(range.upperBound, totalFrames: totalFrames)
            guard endFrame > startFrame else { continue }
            let lane: SubtitleGlobalCanvasLane = segment.isGap ? .silence : .subtitle
            let isOverlapping = lane == .subtitle && overlappingSubtitleIDs.contains(segment.id)
            if isOverlapping { overlapCount += 1 }
            let snapshotSegment = SubtitleGlobalCanvasSegment(
                id: "\(segment.id.uuidString)-\(lane.rawValue)",
                subtitleID: segment.id,
                lane: lane,
                isOverlapping: isOverlapping,
                startFrame: startFrame,
                endFrame: endFrame,
                startFraction: fraction(for: startFrame, totalFrames: totalFrames),
                endFraction: fraction(for: endFrame, totalFrames: totalFrames)
            )
            allSegments.append(snapshotSegment)
            if lane == .silence {
                silenceSegments.append(snapshotSegment)
            } else {
                subtitleSegments.append(snapshotSegment)
            }
        }

        return (
            allSegments: allSegments,
            silenceSegments: silenceSegments,
            subtitleSegments: subtitleSegments,
            overlapCount: overlapCount
        )
    }

    private static func orderedSubtitles(for subtitles: [SubtitleSegment]) -> [SubtitleSegment] {
        guard subtitles.count > 1 else {
            return subtitles
        }

        var alreadyOrdered = true
        for index in 1..<subtitles.count {
            let previous = subtitles[index - 1]
            let current = subtitles[index]
            if previous.start > current.start {
                alreadyOrdered = false
                break
            }
            if previous.start == current.start && previous.index > current.index {
                alreadyOrdered = false
                break
            }
        }

        if alreadyOrdered {
            return subtitles
        }

        return subtitles
            .sorted {
                if $0.start == $1.start {
                    return $0.index < $1.index
                }
                return $0.start < $1.start
            }
    }

    private static func clipOverlayGeometry(
        from clips: [AISSProjectMappedClip],
        totalFrames: Int
    ) -> [SubtitleGlobalCanvasClipOverlayGeometry] {
        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: clips,
            totalFrames: totalFrames,
            selectedClipID: nil
        )
        guard blocks.count > 1 else { return [] }
        return blocks.map { block in
            SubtitleGlobalCanvasClipOverlayGeometry(
                id: block.id,
                startFrame: block.timelineStartFrame,
                endFrame: block.timelineEndFrame,
                startFraction: fraction(for: block.timelineStartFrame, totalFrames: totalFrames),
                endFraction: fraction(for: block.timelineEndFrame, totalFrames: totalFrames)
            )
        }
    }

    private static func clipOverlays(
        from geometry: [SubtitleGlobalCanvasClipOverlayGeometry],
        activeClipID: String?
    ) -> [SubtitleGlobalCanvasClipOverlay] {
        geometry.map { overlay in
            SubtitleGlobalCanvasClipOverlay(
                id: overlay.id,
                startFrame: overlay.startFrame,
                endFrame: overlay.endFrame,
                startFraction: overlay.startFraction,
                endFraction: overlay.endFraction,
                isSelected: overlay.id == activeClipID
            )
        }
    }

    private static func syncedClipID(
        at frame: Int,
        in geometry: [SubtitleGlobalCanvasClipOverlayGeometry]
    ) -> String? {
        geometry.first { clip in
            frame >= clip.startFrame && frame < clip.endFrame
        }?.id ?? geometry.last(where: { $0.endFrame == frame })?.id
    }

    private static func fraction(for frame: Int, totalFrames: Int) -> Double {
        guard totalFrames > 0 else { return 0 }
        return max(0, min(1, Double(frame) / Double(totalFrames)))
    }
}

@MainActor
final class SubtitleGlobalCanvasSnapshotGeometryCacheOwner: ObservableObject {
    private var cachedSignature: SubtitleGlobalCanvasGeometrySignature?
    private var cachedGeometry: SubtitleGlobalCanvasGeometry?
    private(set) var hitCount = 0
    private(set) var rebuildCount = 0

    func geometry(
        subtitles: [SubtitleSegment],
        subtitlesRevision: Int,
        totalFrames: Int,
        fps: Double,
        overlappingSubtitleIDs: Set<UUID>,
        nleTimelineClips: [AISSProjectMappedClip]
    ) -> SubtitleGlobalCanvasGeometry {
        // Key the cache on the monotonic subtitlesRevision instead of hashing all
        // N subtitles on every call. This ran O(N) even on cache HITS — and the
        // mini-map re-evaluates per playback tick — so with many subtitles it was
        // a per-frame O(N) allocation. Revision changes iff the subtitles change,
        // so this is equivalent but O(1) on the hot (hit) path.
        let signature = SubtitleGlobalCanvasGeometrySignature(
            subtitlesRevision: subtitlesRevision,
            totalFrames: totalFrames,
            fps: fps,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            nleTimelineClips: nleTimelineClips
        )
        if cachedSignature == signature, let cachedGeometry {
            hitCount &+= 1
            return cachedGeometry
        }

        let geometry = SubtitleGlobalCanvasSnapshot.makeGeometry(
            subtitles: subtitles,
            totalFrames: totalFrames,
            fps: fps,
            overlappingSubtitleIDs: overlappingSubtitleIDs,
            nleTimelineClips: nleTimelineClips
        )
        cachedSignature = signature
        cachedGeometry = geometry
        rebuildCount &+= 1
        return geometry
    }

    func reset() {
        cachedSignature = nil
        cachedGeometry = nil
        hitCount = 0
        rebuildCount = 0
    }
}

private nonisolated struct SubtitleGlobalCanvasGeometrySignature: Hashable, Sendable {
    private let subtitlesRevision: Int
    private let totalFrames: Int
    private let fpsMilliframe: Int64
    private let overlappingSubtitleIDs: [UUID]
    private let clips: [ClipSignature]

    init(
        subtitlesRevision: Int,
        totalFrames: Int,
        fps: Double,
        overlappingSubtitleIDs: Set<UUID>,
        nleTimelineClips: [AISSProjectMappedClip]
    ) {
        self.subtitlesRevision = subtitlesRevision
        self.totalFrames = totalFrames
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        fpsMilliframe = Int64((normalizedFPS * 1_000).rounded())
        self.overlappingSubtitleIDs = overlappingSubtitleIDs.sorted { lhs, rhs in
            lhs.uuidString < rhs.uuidString
        }
        clips = nleTimelineClips.map(ClipSignature.init)
    }

    private nonisolated struct SubtitleSignature: Hashable, Sendable {
        let id: UUID
        let index: Int
        let startMicros: Int64
        let endMicros: Int64
        let isGap: Bool

        init(_ subtitle: SubtitleSegment) {
            id = subtitle.id
            index = subtitle.index
            startMicros = Int64((subtitle.start * 1_000_000).rounded())
            endMicros = Int64((subtitle.end * 1_000_000).rounded())
            isGap = subtitle.isGap
        }
    }

    private nonisolated struct ClipSignature: Hashable, Sendable {
        let id: String
        let timelineTrackID: String
        let timelineTrackType: String
        let timelineTrackOrder: Int
        let order: Int
        let kindRawValue: String
        let timelineStartFrame: Int
        let timelineEndFrame: Int

        init(_ clip: AISSProjectMappedClip) {
            id = clip.id
            timelineTrackID = clip.timelineTrackID
            timelineTrackType = clip.timelineTrackType
            timelineTrackOrder = clip.timelineTrackOrder
            order = clip.order
            kindRawValue = clip.kind.rawValue
            timelineStartFrame = clip.timelineStartFrame
            timelineEndFrame = clip.timelineEndFrame
        }
    }
}
