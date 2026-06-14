import CoreGraphics
import Foundation

enum SubtitleSegmentDragPreviewPolicy {
    // Product contract: whole-segment move should map drag distance directly to preview movement.
    // Keep 1:1 response for better preview responsiveness.
    static let wholeSegmentMoveTranslationDamping: CGFloat = 1.0
    static let wholeSegmentMoveEnableMagnetSnapping = false

    enum MoveCursorDirection: Sendable {
        case left
        case right
        case none
    }

    static func targetStartFrame(
        contentLocationX: CGFloat,
        touchOffsetX: CGFloat,
        durationFrames: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        let frames = max(totalFrames, 1)
        let duration = max(1, durationFrames)
        let maximumStartFrame = max(0, frames - duration)
        let targetContentX = contentLocationX - touchOffsetX
        let frame = Int((targetContentX / max(contentWidth, 1) * CGFloat(frames)).rounded())
        return max(0, min(maximumStartFrame, frame))
    }

    static func wholeSegmentMoveTargetStartFrame(
        originalStartFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        return max(0, wholeSegmentMoveUnclampedTargetStartFrame(
            originalStartFrame: originalStartFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        ))
    }

    static func wholeSegmentMoveUnclampedTargetStartFrame(
        originalStartFrame: Int,
        translationX: CGFloat,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        let frames = max(totalFrames, 1)
        let rawDeltaFrames = translationX / max(contentWidth, 1) * CGFloat(frames)
        let dampedDeltaFrames = rawDeltaFrames * wholeSegmentMoveTranslationDamping
        return Int((CGFloat(originalStartFrame) + dampedDeltaFrames).rounded())
    }

    static func wholeSegmentMoveInsertionCursorFrame(
        originalStartFrame: Int,
        durationFrames: Int,
        targetStartFrame: Int,
        totalFrames: Int
    ) -> Int {
        let duration = max(1, durationFrames)
        let cursorFrame = targetStartFrame > originalStartFrame
            ? targetStartFrame + duration
            : targetStartFrame
        return FrameClockSync.clampedFrame(cursorFrame, totalFrames: totalFrames)
    }

    static func constrainedMoveCursorFrame(
        cursorFrame: Int,
        direction: MoveCursorDirection,
        source: [SubtitleSegment],
        fps: Double,
        totalFrames: Int,
        excluding segmentIDs: Set<UUID> = []
    ) -> Int {
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let rows = SubtitleTimelineRows.renumber(source)
        let resolvedTotalFrames = max(1, totalFrames)
        var boundaryFrames: Set<Int> = [0, resolvedTotalFrames]
        for segment in rows where !segmentIDs.contains(segment.id) {
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: normalizedFPS)
            boundaryFrames.insert(FrameClockSync.clampedFrame(range.lowerBound, totalFrames: resolvedTotalFrames))
            boundaryFrames.insert(FrameClockSync.clampedFrame(range.upperBound, totalFrames: resolvedTotalFrames))
        }

        let sortedBoundaries = boundaryFrames.sorted()
        guard !sortedBoundaries.isEmpty else {
            return FrameClockSync.clampedFrame(cursorFrame, totalFrames: max(totalFrames, 1))
        }

        let clampedCursor = FrameClockSync.clampedFrame(cursorFrame, totalFrames: resolvedTotalFrames)

        switch direction {
        case .left:
            return sortedBoundaries.last(where: { $0 <= clampedCursor })
                ?? sortedBoundaries.first!
        case .right:
            return sortedBoundaries.first(where: { $0 >= clampedCursor })
                ?? sortedBoundaries.last!
        case .none:
            var bestFrame = sortedBoundaries[0]
            var bestDistance = Int.max
            for boundaryFrame in sortedBoundaries {
                let distance = abs(boundaryFrame - clampedCursor)
                if distance < bestDistance {
                    bestDistance = distance
                    bestFrame = boundaryFrame
                }
            }
            return bestFrame
        }
    }

    static func wholeSegmentMoveInsertionCursorRange(
        cursorFrame: Int,
        direction: MoveCursorDirection,
        durationFrames: Int,
        totalFrames: Int
    ) -> SubtitleBoundaryFrameRange {
        let resolvedTotalFrames = max(1, totalFrames)
        let clampedCursorFrame = FrameClockSync.clampedFrame(cursorFrame, totalFrames: resolvedTotalFrames)
        let duration = max(1, durationFrames)
        switch direction {
        case .left:
            return SubtitleBoundaryFrameRange(
                startFrame: clampedCursorFrame,
                endFrame: FrameClockSync.clampedFrame(clampedCursorFrame + duration, totalFrames: resolvedTotalFrames)
            )
        case .right:
            return SubtitleBoundaryFrameRange(
                startFrame: FrameClockSync.clampedFrame(clampedCursorFrame - duration, totalFrames: resolvedTotalFrames),
                endFrame: clampedCursorFrame
            )
        case .none:
            return SubtitleBoundaryFrameRange(
                startFrame: clampedCursorFrame,
                endFrame: FrameClockSync.clampedFrame(clampedCursorFrame + duration, totalFrames: resolvedTotalFrames)
            )
        }
    }

    static func wholeSegmentMoveTargetStartFrame(
        contentLocationX: CGFloat,
        touchOffsetX: CGFloat,
        originalContentStartX: CGFloat,
        durationFrames _: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        let frames = max(totalFrames, 1)
        let originalStartFrame = Int((originalContentStartX / max(contentWidth, 1) * CGFloat(frames)).rounded())
        let translationX = (contentLocationX - touchOffsetX) - originalContentStartX
        return wholeSegmentMoveTargetStartFrame(
            originalStartFrame: originalStartFrame,
            translationX: translationX,
            totalFrames: totalFrames,
            contentWidth: contentWidth
        )
    }

    static func contentX(
        frame: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> CGFloat {
        let frames = max(totalFrames, 1)
        return max(0, min(contentWidth, CGFloat(FrameClockSync.clampedFrame(frame, totalFrames: frames)) / CGFloat(frames) * contentWidth))
    }

    static func unclampedContentX(
        frame: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> CGFloat {
        let frames = max(totalFrames, 1)
        return CGFloat(frame) / CGFloat(frames) * contentWidth
    }

    static func parentFrameRangesForBodyMovePreview(
        from subtitles: [SubtitleSegment],
        segmentID: UUID,
        targetStartFrame: Int,
        fps: Double,
        totalFrames: Int,
        magnetSnappingStrengthStep: Int = EditorInterfaceSettings.defaultMagnetSnappingStrengthStep
    ) -> [UUID: SubtitleBoundaryFrameRange] {
        SubtitleBoundaryAdjustment.movedFrameRanges(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
    }

    static func visualOffsetX(
        originalStartFrame: Int,
        targetStartFrame: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> CGFloat {
        let frames = max(totalFrames, 1)
        let deltaFrames = targetStartFrame - originalStartFrame
        return CGFloat(deltaFrames) / CGFloat(frames) * contentWidth
    }
}
