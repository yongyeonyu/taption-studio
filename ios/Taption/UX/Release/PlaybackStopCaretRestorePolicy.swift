import Foundation

/// Owner (07-18, 355): the segment + committed stop frame a programmatic
/// playback-stop restore is selecting. Carrying the frame lets the row
/// selection preserve the exact committed stop position instead of seeking to
/// the segment start.
struct ProgrammaticCaretRestoreSelection: Equatable {
    let segmentID: UUID
    let committedFrame: Int
}

/// Owner (07-18, dex-owner-keyboard-ui-batch-355): pure resolution of the
/// subtitle whose caret is restored when playback stops inside subtitle edit
/// mode.
///
/// The device evidence (`playback-stop-diagnosis-20260718-122445`) showed a
/// stale-frame restore: playback started in one segment, crossed into another,
/// and the stop restore snapped the playhead back to the ORIGINAL segment start
/// because the restore target was computed from a pre-commit frame. The fix
/// funnels every restore-target decision through this policy so it can be unit
/// tested against the committed stop frame and cross-segment / gap cases.
enum PlaybackStopCaretRestorePolicy {
    /// The subtitle whose caret should be restored for a committed stop frame,
    /// or `nil` when the frame lands in a gap (keyboard is retained but no
    /// caret is acquired until the playhead later enters a real subtitle).
    ///
    /// - Parameters:
    ///   - subtitles: the timeline (or editor) subtitle rows in document order.
    ///   - committedFrame: the actual, committed stop frame — never the frame
    ///     playback started from.
    ///   - fps: the timeline frame rate used to project each segment's range.
    static func restoreTargetID(
        subtitles: [SubtitleSegment],
        committedFrame: Int,
        fps: Double
    ) -> UUID? {
        subtitles.first { segment in
            guard !segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            // The existing callers treat the projected upper bound as an
            // exclusive end frame; keep that predicate identical so this policy
            // is a behavioural no-op except for the committed-frame guarantee.
            return range.lowerBound <= committedFrame && committedFrame < range.upperBound
        }?.id
    }
}
