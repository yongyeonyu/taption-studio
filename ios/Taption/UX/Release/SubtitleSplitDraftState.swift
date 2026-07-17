import Foundation

struct SubtitleSplitDraftState: Identifiable, Equatable, Sendable {
    let id: UUID
    let segmentID: UUID
    var splitFrame: Int
    let originalText: String
    var textCursor: Int

    var textParts: SubtitleTextSliceParts {
        SubtitleTextSlice.parts(in: originalText, at: textCursor)
    }

    var preview: SubtitleSegmentSplitPreview {
        let parts = textParts
        return SubtitleSegmentSplitPreview(
            segmentID: segmentID,
            previewRightSegmentID: id,
            splitFrame: splitFrame,
            leftText: parts.left,
            rightText: parts.right
        )
    }

    init(
        segment: SubtitleSegment,
        splitFrame: Int,
        fps: Double,
        previewRightSegmentID: UUID = UUID()
    ) {
        self.id = previewRightSegmentID
        self.segmentID = segment.id
        self.splitFrame = splitFrame
        self.originalText = segment.text

        let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .floor)
        let endFrame = FrameClockSync.frame(for: segment.end, fps: fps, mode: .ceil)
        let span = max(1, endFrame - startFrame)
        let ratio = max(0, min(1, Double(splitFrame - startFrame) / Double(span)))
        let estimatedCursor = Int((Double(segment.text.count) * ratio).rounded())
        self.textCursor = SubtitleTextSlice.nearestSplitIndex(in: segment.text, near: estimatedCursor)
    }

    func updatingTextCursor(_ cursor: Int) -> SubtitleSplitDraftState {
        var draft = self
        draft.textCursor = SubtitleTextSlice.nearestSplitIndex(in: originalText, near: cursor)
        return draft
    }

    func updatingSplitFrame(
        _ frame: Int,
        segmentFrameRange: ClosedRange<Int>
    ) -> SubtitleSplitDraftState {
        var draft = self
        draft.splitFrame = SubtitleSplitPlayheadDragPolicy.clampedSplitFrame(
            frame,
            segmentFrameRange: segmentFrameRange
        )
        return draft
    }
}

nonisolated enum SubtitleSplitPlayheadDragPolicy {
    static func clampedSplitFrame(
        _ requestedFrame: Int,
        segmentFrameRange: ClosedRange<Int>
    ) -> Int {
        // Review A5: a 1-frame segment (n...n) previously clamped to n+1 —
        // OUTSIDE the segment. The split point can never leave the range.
        let minimum = min(segmentFrameRange.lowerBound + 1, segmentFrameRange.upperBound)
        let maximum = max(minimum, segmentFrameRange.upperBound - 1)
        return min(max(requestedFrame, minimum), min(maximum, segmentFrameRange.upperBound))
    }
}
