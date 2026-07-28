import Foundation

/// v360 (device 20260718-164344 + 20260718-163012): pure decision for the frame
/// `selectSubtitleAndSyncPlayback` seeks to when a subtitle row is selected.
///
/// The bug this encodes against: a re-anchor of the ALREADY-selected segment
/// (text-focus reacquisition, touch-widget relayout churn, editor-row re-tap of
/// the same row) arrived with `preferredFrame == nil` and snapped the playhead to
/// the segment START — while editing segment [893…1080] at frame 969, the
/// trackpad relayout re-selection sought to 893 ("드래그하면 현재 위치가 아니라
/// 앞쪽으로 날라가는" — the playhead flies to the front). A same-segment re-anchor
/// with the playhead already inside the segment keeps the current frame; a
/// genuine selection of a DIFFERENT segment (or a re-select whose playhead left
/// the segment) still lands on the segment start, and an explicit
/// `preferredFrame` is always honored (clamped into the playable range).
nonisolated enum PlaybackSelectionSyncFramePolicy {
    static func targetFrame(
        preferredFrame: Int?,
        segmentStartFrame: Int,
        upperPlayableFrame: Int,
        isReanchorOfSelectedSegment: Bool,
        currentFrame: Int
    ) -> Int {
        if let preferredFrame {
            return min(max(preferredFrame, segmentStartFrame), upperPlayableFrame)
        }
        if isReanchorOfSelectedSegment,
           currentFrame >= segmentStartFrame,
           currentFrame <= upperPlayableFrame {
            return currentFrame
        }
        return segmentStartFrame
    }
}
