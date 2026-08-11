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
    /// Contract 15-1: the visible-window box is published as a project-frame
    /// range, not only as a normalized fraction. The retained overview overlay
    /// paints from these frames so the mini-map box and the detailed timeline
    /// answer "which frames are on screen" with the same integer.
    let viewportStartFrame: Int
    let viewportEndFrame: Int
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
        let viewportWindow = visibleViewportWindow(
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
            viewportStartFrame: viewportWindow.startFrame,
            viewportEndFrame: viewportWindow.endFrame,
            viewportStartFraction: viewportWindow.start,
            viewportEndFraction: viewportWindow.end,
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

    private static func visibleViewportWindow(
        currentFrame: Int,
        totalFrames: Int,
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        viewportWidth: CGFloat,
        followsPlaybackCentered: Bool
    ) -> (startFrame: Int, endFrame: Int, start: Double, end: Double) {
        let safeViewportWidth = max(1, viewportWidth)
        let contentWidth = zoomState.contentWidth(fitting: safeViewportWidth)
        guard !zoomState.isFitToView, contentWidth > safeViewportWidth else {
            return (startFrame: 0, endFrame: max(1, totalFrames), start: 0, end: 1)
        }

        let playheadContentX = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        ).contentX(forFrame: currentFrame)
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
        // Contract 8/15-1: both window edges are resolved once, here, through
        // the shared frame transform. Paint sites consume the frames; they must
        // not re-derive a frame from a fraction, and no new quantization API is
        // introduced (`TimelineFrameXTransform.contentFrame(atContentX:)` is the
        // same transform the detailed lanes use).
        let transform = TimelineFrameXTransform(
            contentWidth: contentWidth,
            totalFrames: totalFrames
        )
        let startFrame = transform.contentFrame(atContentX: left)
        let endFrame = max(startFrame, transform.contentFrame(atContentX: right))
        return (
            startFrame: startFrame,
            endFrame: endFrame,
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
        guard !blocks.isEmpty else { return [] }
        if blocks.count == 1, let block = blocks.first {
            return [
                SubtitleGlobalCanvasClipOverlayGeometry(
                    id: block.id,
                    startFrame: 0,
                    endFrame: totalFrames,
                    startFraction: 0,
                    endFraction: 1
                )
            ]
        }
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
        TimelineFrameXTransform(
            contentWidth: 1,
            totalFrames: totalFrames
        ).normalizedPosition(forFrame: frame)
    }
}

/// Contract 15 — the global overview's viewport box (15-1) and playhead line
/// (15-2) live in the same project-frame domain as every other synchronized
/// surface.
///
/// IMPORTANT!! Every X here is produced by `TimelineFrameXTransform`, the same
/// frame→content transform the ruler, waveform, clip and subtitle lanes use. No
/// paint site may recover a position by multiplying a normalized `Double`
/// fraction, and no new quantization helper is introduced.
///
/// Cosmetic stroke geometry is applied *after* these positions and never feeds
/// back into them. That feedback was the measured defect: the shipped path
/// evaluated the playhead's relative position against the already-inset stroke
/// rect, so the red line was displaced by up to one point wherever the playhead
/// was not exactly at the box centre — 17.6 frames on 10 min @ 30 fps,
/// 52.7 frames on 30 min @ 30 fps and 210.9 frames on 60 min @ 60 fps at a
/// 1024 pt mini-map. Centred playback hid it because the inset is symmetric.
nonisolated enum SubtitleGlobalCanvasFrameGeometry {
    /// Viewport-box stroke width. The stroke is centred on its path, so the
    /// path is inset by half of it and the painted band's *outer* edge lands on
    /// the frame-exact edge.
    static let viewportBoxLineWidth: CGFloat = 2
    static let playheadLineWidth: CGFloat = 1.5
    /// Visibility floor only: past roughly 100x zoom the true window is
    /// sub-pixel wide on the mini-map. Never consumed by the playhead.
    static let minimumViewportBoxWidth: CGFloat = 2

    struct ViewportBox: Equatable, Sendable {
        /// Stroke path rect (inset inward by half the stroke where it fits).
        let pathRect: CGRect
        /// Outer edges of the painted band — what the owner actually sees.
        let paintedMinX: CGFloat
        let paintedMaxX: CGFloat
        /// Frame-exact edges before any cosmetic clamp.
        let baseMinX: CGFloat
        let baseMaxX: CGFloat
        let isMinimumWidthClamped: Bool
    }

    static func x(
        forFrame frame: Int,
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> CGFloat {
        transform(canvasWidth: canvasWidth, totalFrames: totalFrames)
            .contentX(forFrame: frame)
    }

    static func frame(
        atCanvasX x: CGFloat,
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> Int {
        transform(canvasWidth: canvasWidth, totalFrames: totalFrames)
            .contentFrame(atContentX: x)
    }

    /// Unit-width position of a frame. Used only to hand a live pinch scale to
    /// `TimelinePinchGlobalViewportProjectionPolicy`, which is defined on unit
    /// ranges; the projected range is converted straight back to frames.
    static func unitPosition(forFrame frame: Int, totalFrames: Int) -> Double {
        transform(canvasWidth: 1, totalFrames: totalFrames)
            .normalizedPosition(forFrame: frame)
    }

    static func frame(atUnitPosition position: Double, totalFrames: Int) -> Int {
        transform(canvasWidth: 1, totalFrames: totalFrames)
            .contentFrame(atContentX: CGFloat(position))
    }

    /// Playhead X for contract 15-2. Depends on the playhead frame alone, so a
    /// minimum-width clamp or stroke inset on the box cannot move the red line.
    static func playheadX(
        playheadFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> CGFloat {
        canvasBounds.minX + x(
            forFrame: playheadFrame,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
    }

    static func viewportBox(
        startFrame: Int,
        endFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> ViewportBox {
        let baseMinX = canvasBounds.minX + x(
            forFrame: startFrame,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        let baseMaxX = max(
            baseMinX,
            canvasBounds.minX + x(
                forFrame: endFrame,
                canvasWidth: canvasBounds.width,
                totalFrames: totalFrames
            )
        )
        let baseWidth = baseMaxX - baseMinX
        let clampedWidth = max(minimumViewportBoxWidth, baseWidth)
        var rect = CGRect(
            x: baseMinX,
            y: canvasBounds.minY + 2,
            width: clampedWidth,
            height: max(1, canvasBounds.height - 5)
        )
        let strokeInset = viewportBoxLineWidth / 2
        let insetsStroke = rect.width > viewportBoxLineWidth * 2
        if insetsStroke {
            rect = rect.insetBy(dx: strokeInset, dy: 0).intersection(canvasBounds)
        }
        let appliedInset = insetsStroke ? strokeInset : 0
        return ViewportBox(
            pathRect: rect,
            paintedMinX: rect.minX - appliedInset,
            paintedMaxX: rect.maxX + appliedInset,
            baseMinX: baseMinX,
            baseMaxX: baseMaxX,
            isMinimumWidthClamped: clampedWidth > baseWidth
        )
    }

    /// `global_playhead_delta` — the drawn red line round-tripped back into the
    /// frame domain minus the frame the surface was asked to present. Target 0.
    static func playheadDeltaFrames(
        drawnX: CGFloat,
        playheadFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> Int {
        let recovered = frame(
            atCanvasX: drawnX - canvasBounds.minX,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        return recovered - FrameClockSync.clampedFrame(
            playheadFrame,
            totalFrames: max(1, totalFrames)
        )
    }

    /// `global_viewport_box_delta` — the painted band's outer edges round-tripped
    /// back into the frame domain minus the published window. Target 0; it can
    /// only be non-zero while `isMinimumWidthClamped` is true, which is the
    /// deliberate sub-pixel visibility floor rather than a domain error.
    static func viewportBoxDeltaFrames(
        box: ViewportBox,
        startFrame: Int,
        endFrame: Int,
        canvasBounds: CGRect,
        totalFrames: Int
    ) -> Int {
        let recoveredStart = frame(
            atCanvasX: box.paintedMinX - canvasBounds.minX,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        let recoveredEnd = frame(
            atCanvasX: box.paintedMaxX - canvasBounds.minX,
            canvasWidth: canvasBounds.width,
            totalFrames: totalFrames
        )
        let clamped = FrameClockSync.clampedFrame(
            startFrame,
            totalFrames: max(1, totalFrames)
        )
        let clampedEnd = FrameClockSync.clampedFrame(
            endFrame,
            totalFrames: max(1, totalFrames)
        )
        return max(
            abs(recoveredStart - clamped),
            abs(recoveredEnd - clampedEnd)
        )
    }

    private static func transform(
        canvasWidth: CGFloat,
        totalFrames: Int
    ) -> TimelineFrameXTransform {
        TimelineFrameXTransform(
            contentWidth: max(0, canvasWidth),
            totalFrames: max(1, totalFrames)
        )
    }
}

/// Sampling gate for the contract-15 diagnostic. A violation must be visible
/// immediately, but a healthy overview repaints on every playback tick and
/// every pinch input frame, so the healthy path is rate limited instead of
/// logging per frame.
nonisolated enum SubtitleGlobalCanvasFrameSyncDiagnosticPolicy {
    static let healthySampleInterval: Double = 1.0
    static let violationSampleInterval: Double = 0.25

    static func shouldLog(
        isViolation: Bool,
        now: Double,
        lastLoggedAt: Double?
    ) -> Bool {
        guard let lastLoggedAt else { return true }
        let interval = isViolation
            ? violationSampleInterval
            : healthySampleInterval
        return now - lastLoggedAt >= interval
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
        fpsMilliframe = Int64(
            FrameTimeQuantizer.rateCacheKey(fps: normalizedFPS)
        )
        self.overlappingSubtitleIDs = overlappingSubtitleIDs.sorted { lhs, rhs in
            lhs.uuidString < rhs.uuidString
        }
        clips = nleTimelineClips.map(ClipSignature.init)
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
