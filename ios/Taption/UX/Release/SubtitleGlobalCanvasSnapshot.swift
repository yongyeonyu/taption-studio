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

struct SubtitleGlobalCanvasSegmentLanes: Equatable, Sendable {
    let allSegments: [SubtitleGlobalCanvasSegment]
    let silenceSegments: [SubtitleGlobalCanvasSegment]
    let subtitleSegments: [SubtitleGlobalCanvasSegment]
    let overlapCount: Int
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
        zoomState: TimelineZoomState,
        viewportState: TimelineViewportState,
        viewportWidth: CGFloat,
        followsPlaybackCentered: Bool,
        segmentLanes: SubtitleGlobalCanvasSegmentLanes? = nil,
        trustsRequestedTotalFrames: Bool = false
    ) -> SubtitleGlobalCanvasSnapshot {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let totalFrames: Int
        if trustsRequestedTotalFrames {
            totalFrames = max(1, requestedTotalFrames)
        } else {
            let inferredTotalFrames = FrameClockSync.maxUpperFrame(for: subtitles, fps: normalizedFPS)
            totalFrames = max(1, requestedTotalFrames, inferredTotalFrames)
        }
        let playheadFrame = FrameClockSync.clampedFrame(currentFrame, totalFrames: totalFrames)
        let viewportFractions = visibleViewportFractions(
            currentFrame: playheadFrame,
            totalFrames: totalFrames,
            zoomState: zoomState,
            viewportState: viewportState,
            viewportWidth: viewportWidth,
            followsPlaybackCentered: followsPlaybackCentered
        )
        let built = segmentLanes ?? Self.segmentLanes(
            from: subtitles,
            fps: normalizedFPS,
            totalFrames: totalFrames,
            overlappingSubtitleIDs: overlappingSubtitleIDs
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
            segments: built.allSegments
        )
    }

    func frame(atViewportX x: CGFloat, width: CGFloat) -> Int {
        let safeWidth = max(1, width)
        let fraction = max(0, min(1, Double(x / safeWidth)))
        return FrameClockSync.clampedFrame(Int((Double(totalFrames) * fraction).rounded()), totalFrames: totalFrames)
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

    static func segmentLanes(
        from subtitles: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        overlappingSubtitleIDs: Set<UUID>
    ) -> SubtitleGlobalCanvasSegmentLanes {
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

        return SubtitleGlobalCanvasSegmentLanes(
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

    private static func fraction(for frame: Int, totalFrames: Int) -> Double {
        guard totalFrames > 0 else { return 0 }
        return max(0, min(1, Double(frame) / Double(totalFrames)))
    }
}

final class SubtitleGlobalCanvasSegmentCache {
    private struct Key: Equatable {
        let renderFingerprint: Int
        let totalFrames: Int
        let fpsMilliframe: Int
        let overlappingIDs: [UUID]
    }

    private var cachedKey: Key?
    private var cachedLanes: SubtitleGlobalCanvasSegmentLanes?

    func segmentLanes(
        subtitles: [SubtitleSegment],
        renderFingerprint: Int,
        totalFrames: Int,
        fps: Double,
        overlappingSubtitleIDs: Set<UUID>
    ) -> SubtitleGlobalCanvasSegmentLanes {
        let key = Key(
            renderFingerprint: renderFingerprint,
            totalFrames: max(1, totalFrames),
            fpsMilliframe: Int((FrameClockSync.normalizeFPS(fps) * 1_000).rounded()),
            overlappingIDs: overlappingSubtitleIDs.sorted { $0.uuidString < $1.uuidString }
        )
        if let cachedKey, cachedKey == key, let cachedLanes {
            return cachedLanes
        }

        let lanes = SubtitleGlobalCanvasSnapshot.segmentLanes(
            from: subtitles,
            fps: fps,
            totalFrames: key.totalFrames,
            overlappingSubtitleIDs: overlappingSubtitleIDs
        )
        cachedKey = key
        cachedLanes = lanes
        return lanes
    }
}
