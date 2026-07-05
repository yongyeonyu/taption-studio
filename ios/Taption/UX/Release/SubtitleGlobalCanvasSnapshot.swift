import CoreGraphics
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
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let inferredTotalFrames = FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
        let inferredClipTotalFrames = nleTimelineClips.map(\.timelineEndFrame).max() ?? 0
        let totalFrames = max(1, requestedTotalFrames, inferredTotalFrames, inferredClipTotalFrames)
        let playheadFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: totalFrames)
        let viewportFractions = visibleViewportFractions(
            currentFrame: playheadFrame,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            viewportWidth: viewportWidth,
            followsPlaybackCentered: followsPlaybackCentered
        )
        let built = segmentsByLane(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            overlappingSubtitleIDs: overlappingSubtitleIDs
        )
        let playheadClipID = NLEMulticlipTimelinePlanner.syncedClipID(
            at: playheadFrame,
            in: nleTimelineClips
        )
        let activeClipID = followsPlaybackCentered
            ? playheadClipID
            : playheadClipID ?? selectedNLEClipID
        let clipOverlays = clipOverlays(
            from: nleTimelineClips,
            activeClipID: activeClipID,
            totalFrames: totalFrames
        )
        return SubtitleGlobalCanvasSnapshot(
            totalFrames: totalFrames,
            playheadFrame: playheadFrame,
            playheadFraction: fraction(for: playheadFrame, totalFrames: totalFrames),
            viewportStartFraction: viewportFractions.start,
            viewportEndFraction: viewportFractions.end,
            silenceSegments: built.silenceSegments,
            subtitleSegments: built.subtitleSegments,
            overlapCount: built.overlapCount,
            segments: built.allSegments,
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

    private static func clipOverlays(
        from clips: [AISSProjectMappedClip],
        activeClipID: String?,
        totalFrames: Int
    ) -> [SubtitleGlobalCanvasClipOverlay] {
        let blocks = NLEMulticlipTimelinePlanner.clipStripBlocks(
            for: clips,
            totalFrames: totalFrames,
            selectedClipID: activeClipID
        )
        guard blocks.count > 1 else { return [] }
        return blocks.map { block in
            SubtitleGlobalCanvasClipOverlay(
                id: block.id,
                startFrame: block.timelineStartFrame,
                endFrame: block.timelineEndFrame,
                startFraction: fraction(for: block.timelineStartFrame, totalFrames: totalFrames),
                endFraction: fraction(for: block.timelineEndFrame, totalFrames: totalFrames),
                isSelected: block.isSelected
            )
        }
    }

    private static func fraction(for frame: Int, totalFrames: Int) -> Double {
        guard totalFrames > 0 else { return 0 }
        return max(0, min(1, Double(frame) / Double(totalFrames)))
    }
}
