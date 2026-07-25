import Foundation
import CoreGraphics

/// Owner (07-25): the cut-boundary ✕ (merge/heal-join) control must (a) be
/// tappable even when the fixed-center playhead overlay sits on top of it and
/// (b) appear ONLY at seams where the merge is a pure un-cut — the two clips
/// come from the same source instance and the left clip's source range ends
/// exactly where the right clip's begins, with no retime.
///
/// This is display/hit policy only: it reads clip fields, never mutates them,
/// and the actual merge commit keeps flowing through the existing join engine.
/// Pure functions in the UI layer (same style as `nleMediaOutputUnchanged`),
/// deliberately NOT touching `NLEMulticlipTimelinePlanner`.
nonisolated enum NLEClipCutBoundaryMergeDisplayPolicy {
    /// True when `right` continues `left` exactly: same track, same source
    /// video (instance lineage or legacy `_cut_` derived id), identical fps
    /// (no retime), and `left.sourceEndFrame == right.sourceStartFrame` with
    /// the clips timeline-contiguous. Mirrors the planner's heal-join
    /// requirements so a shown ✕ can always commit.
    static func isExactSourceContinuationSeam(
        left: AISSProjectMappedClip,
        right: AISSProjectMappedClip
    ) -> Bool {
        let sharesInstanceLineage = !left.sourceInstanceID.isEmpty
            && left.sourceInstanceID == right.sourceInstanceID
        let hasLegacyDerivedID = right.id.hasPrefix("\(left.id)_cut_")
            || left.id.hasPrefix("\(right.id)_cut_")
        return left.kind == right.kind
            && left.timelineTrackID == right.timelineTrackID
            && left.timelineTrackType == right.timelineTrackType
            && left.timelineTrackOrder == right.timelineTrackOrder
            && left.sourceURL == right.sourceURL
            && left.displayName == right.displayName
            && left.timelineEndFrame == right.timelineStartFrame
            && left.sourceEndFrame == right.sourceStartFrame
            && left.sourceMediaFrameCount == right.sourceMediaFrameCount
            && FrameClockSync.normalizeFPS(left.fps)
                == FrameClockSync.normalizeFPS(right.fps)
            && (sharesInstanceLineage || hasLegacyDerivedID)
    }

    /// Seam frames (a left clip's `timelineEndFrame`) where the ✕ merge
    /// control is allowed. Uses the same ordering/pairing as the clip strip:
    /// video clips in timeline order, paired with the next clip on the same
    /// track.
    static func mergeEligibleSeamFrames(
        in clips: [AISSProjectMappedClip]
    ) -> [Int] {
        let videoClips = clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        return videoClips.enumerated().compactMap { index, clip in
            guard let next = videoClips[(index + 1)...].first(where: {
                $0.timelineTrackID == clip.timelineTrackID
            }) else { return nil }
            guard isExactSourceContinuationSeam(left: clip, right: next) else {
                return nil
            }
            return clip.timelineEndFrame
        }
    }

    /// The ✕ control's hit region in shared-overlay coordinates. The control
    /// renders inside `NLEClipStripView` at the top of the clip rail
    /// (strip-local y = 8, 15pt glyph); `clipRailTopY` is the overlay-space
    /// rail top (`PlayheadInteractiveSliceLayout.clipTopY`).
    static let deleteControlCenterYOffset: CGFloat = 8
    static let deleteControlHitSize: CGFloat = 26

    static func deleteControlExclusionRect(
        seamCenterX: CGFloat,
        clipRailTopY: CGFloat
    ) -> CGRect {
        CGRect(
            x: seamCenterX - deleteControlHitSize / 2,
            y: clipRailTopY + deleteControlCenterYOffset - deleteControlHitSize / 2,
            width: deleteControlHitSize,
            height: deleteControlHitSize
        )
    }
}
