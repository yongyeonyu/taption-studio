import CoreGraphics
import Foundation

enum SubtitleSegmentDragPreviewPolicy {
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
        let originalRanges = SubtitleBoundaryAdjustment.frameRanges(from: subtitles, fps: fps)
        var previewRanges = SubtitleBoundaryAdjustment.movedFrameRanges(
            from: subtitles,
            segmentID: segmentID,
            targetStartFrame: targetStartFrame,
            fps: fps,
            totalFrames: totalFrames,
            magnetSnappingStrengthStep: magnetSnappingStrengthStep
        )
        if let originalRange = originalRanges[segmentID] {
            previewRanges[segmentID] = originalRange
        }
        return previewRanges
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
