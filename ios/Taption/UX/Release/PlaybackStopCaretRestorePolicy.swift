import Foundation

/// The segment + committed playhead frame a programmatic caret restore is
/// selecting. Playback-stop and scrub completion both use it so a focus
/// callback cannot seek back to the segment start.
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
    ///   - totalFrames: the media frame count. Natural completion publishes
    ///     this exclusive upper bound, so target lookup uses its last frame.
    ///   - fps: the timeline frame rate used to project each segment's range.
    static func restoreTargetID(
        subtitles: [SubtitleSegment],
        committedFrame: Int,
        totalFrames: Int,
        fps: Double
    ) -> UUID? {
        let lookupFrame = totalFrames > 0 && committedFrame >= totalFrames
            ? totalFrames - 1
            : committedFrame
        return subtitles.first { segment in
            guard !segment.isGap else { return false }
            let range = FrameClockSync.segmentFrameRange(for: segment, fps: fps)
            // The existing callers treat the projected upper bound as an
            // exclusive end frame; keep that predicate identical so this policy
            // is a behavioural no-op except for the committed-frame guarantee.
            return range.lowerBound <= lookupFrame && lookupFrame < range.upperBound
        }?.id
    }
}
