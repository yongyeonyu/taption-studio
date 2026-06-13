import CoreGraphics
import Foundation

enum SubtitleSegmentDragPreviewPolicy {
    // Product contract: whole-segment move should stay controllable and must
    // ignore editor magnet settings while the user is repositioning a segment.
    static let wholeSegmentMoveTranslationDamping: CGFloat = 0.42
    static let wholeSegmentMoveEnableMagnetSnapping = false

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
        let targetContentX = max(0, min(contentWidth, contentLocationX - touchOffsetX))
        let frame = Int((targetContentX / max(contentWidth, 1) * CGFloat(frames)).rounded())
        return max(0, min(maximumStartFrame, frame))
    }

    static func wholeSegmentMoveTargetStartFrame(
        contentLocationX: CGFloat,
        touchOffsetX: CGFloat,
        originalContentStartX: CGFloat,
        durationFrames: Int,
        totalFrames: Int,
        contentWidth: CGFloat
    ) -> Int {
        let rawTargetContentX = contentLocationX - touchOffsetX
        let dampedTargetContentX = originalContentStartX
            + (rawTargetContentX - originalContentStartX) * wholeSegmentMoveTranslationDamping
        return targetStartFrame(
            contentLocationX: dampedTargetContentX + touchOffsetX,
            touchOffsetX: touchOffsetX,
            durationFrames: durationFrames,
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
