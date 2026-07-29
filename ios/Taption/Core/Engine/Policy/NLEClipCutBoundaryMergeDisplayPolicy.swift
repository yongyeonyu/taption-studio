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
        // Owner (07-25): a seam's verdict may not depend on where else the
        // timeline was cut. The direct `a` -> `a_cut_n` prefix test did: cutting
        // `a` again renames the left piece's neighbour to a sibling
        // (`a_cut_150` next to `a_cut_300`), and the untouched seam between them
        // silently lost its ✕. Comparing cut-lineage ROOTS is the same evidence
        // read order-independently.
        let sharesCutLineageRoot = cutLineageRoot(of: left.id)
            == cutLineageRoot(of: right.id)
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
            && (sharesInstanceLineage || sharesCutLineageRoot)
    }

    /// The clip id a split lineage grew from: everything before the first
    /// `_cut_<frame>` marker the split planner appends. `a`, `a_cut_150` and
    /// `a_cut_300_cut_600` all resolve to `a`, so two split siblings recognise
    /// each other no matter which cut was made first. The marker must be
    /// followed by a digit, so a source-name slug that merely contains `_cut_`
    /// is left whole and independent media adds keep distinct roots.
    private static func cutLineageRoot(of clipID: String) -> Substring {
        var searchStart = clipID.startIndex
        while let marker = clipID.range(
            of: "_cut_",
            range: searchStart..<clipID.endIndex
        ) {
            if marker.upperBound < clipID.endIndex,
               clipID[marker.upperBound].isNumber {
                return clipID[clipID.startIndex..<marker.lowerBound]
            }
            searchStart = marker.upperBound
        }
        return clipID[...]
    }

    /// Ids of the LEFT clip of every merge-eligible seam. Identity-keyed on
    /// purpose: a seam's timeline frame moves whenever anything earlier on the
    /// timeline is trimmed, so keying the answer by frame would make an
    /// untouched boundary's verdict depend on edits elsewhere. Uses the same
    /// ordering/pairing as the clip strip: video clips in timeline order,
    /// paired with the next clip on the same track.
    static func mergeEligibleSeamClipIDs(
        in clips: [AISSProjectMappedClip]
    ) -> Set<String> {
        Set(eligibleSeams(in: clips).map(\.leftClipID))
    }

    /// Seam frames (a left clip's `timelineEndFrame`) where the ✕ merge
    /// control is allowed. Frame-keyed variant for geometry only (the playhead
    /// hit-exclusion rects); display gating uses `mergeEligibleSeamClipIDs`.
    static func mergeEligibleSeamFrames(
        in clips: [AISSProjectMappedClip]
    ) -> [Int] {
        eligibleSeams(in: clips).map(\.seamFrame)
    }

    private static func eligibleSeams(
        in clips: [AISSProjectMappedClip]
    ) -> [(leftClipID: String, seamFrame: Int)] {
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
            return (clip.id, clip.timelineEndFrame)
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

    /// Build 664: which seam a CLIP-RAIL tap landed on.
    ///
    /// The ✕ glyph is paint only — a `UIControl` that accepted the touch owned
    /// the whole gesture and could never hand a drag back to the timeline. The
    /// clip rail underneath now owns the touch and asks this for the tap
    /// verdict, so tap → merge and drag → timeline come from one arbiter.
    ///
    /// `localX`/`localY` are in the tapped clip button's local space (origin at
    /// the rail's top-leading corner, width `visualWidth`, the rail's height).
    /// Both boundaries are considered because the 26pt ✕ box straddles the
    /// seam: its left half lies on the left clip, its right half on the right
    /// clip. Returns `nil` for a clip-body tap, which keeps select/seek.
    ///
    /// Pure geometry: the post-cut grace gate stays with the arming store.
    static func tappedSeamFrame(
        localX: CGFloat,
        localY: CGFloat,
        visualWidth: CGFloat,
        timelineStartFrame: Int,
        timelineEndFrame: Int,
        hasLeadingSeamControl: Bool,
        hasTrailingSeamControl: Bool
    ) -> Int? {
        guard localX.isFinite, localY.isFinite, visualWidth.isFinite else {
            return nil
        }
        let half = deleteControlHitSize / 2
        guard abs(localY - deleteControlCenterYOffset) <= half else { return nil }
        if hasTrailingSeamControl, abs(localX - visualWidth) <= half {
            return timelineEndFrame
        }
        if hasLeadingSeamControl, localX >= -half, localX <= half {
            return timelineStartFrame
        }
        return nil
    }
}
