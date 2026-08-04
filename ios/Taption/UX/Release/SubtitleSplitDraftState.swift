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

    /// What the touch widget needs to drag this draft's handle. Reading the
    /// live cursor here keeps the pad and the dialog's diamond on one value.
    var trackpadHandleState: SubtitleSplitTrackpadHandleState {
        SubtitleSplitTrackpadHandleState(
            cursor: textCursor,
            textLength: originalText.count
        )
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
        originalText: String? = nil,
        previewRightSegmentID: UUID = UUID()
    ) {
        let resolvedText = originalText ?? segment.text
        self.id = previewRightSegmentID
        self.segmentID = segment.id
        self.splitFrame = splitFrame
        self.originalText = resolvedText

        let startFrame = FrameClockSync.frame(for: segment.start, fps: fps, mode: .floor)
        let endFrame = FrameClockSync.frame(for: segment.end, fps: fps, mode: .ceil)
        let span = max(1, endFrame - startFrame)
        let ratio = max(0, min(1, Double(splitFrame - startFrame) / Double(span)))
        let estimatedCursor = Int((Double(resolvedText.count) * ratio).rounded())
        self.textCursor = SubtitleTextSlice.nearestSplitIndex(in: resolvedText, near: estimatedCursor)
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
        draft.splitFrame = min(
            max(frame, segmentFrameRange.lowerBound),
            segmentFrameRange.upperBound
        )
        return draft
    }
}
