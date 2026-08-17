import Foundation
import TaptionCoreEngine

/// Resolves seams where merging is a pure un-cut: both clips come from the
/// same source instance and the left source range ends exactly where the right
/// one begins, with no retime.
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
    /// requirements so every exposed merge route can commit.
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
        // silently lost eligibility. Comparing cut-lineage ROOTS is the same evidence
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

    /// Seam frames used by the retained playhead-up and two-finger merge paths.
    static func mergeEligibleSeamFrames(
        in clips: [AISSProjectMappedClip]
    ) -> [Int] {
        eligibleSeams(in: clips).map(\.seamFrame)
    }

    /// Exact transport-button merge target. Unlike the retained two-finger and
    /// playhead-up gestures, this route has zero tolerance and is suppressed at
    /// a dissolve boundary.
    static func exactMergeEligibleSeamFrame(
        at playheadFrame: Int,
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition]
    ) -> Int? {
        let blockedPairs = Set(transitions.map(\.pair))
        let videoClips = clips
            .filter(\.isVideoTimelineClip)
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        for (index, left) in videoClips.enumerated() {
            guard left.timelineEndFrame == playheadFrame,
                  let right = videoClips[(index + 1)...].first(where: {
                      $0.timelineTrackID == left.timelineTrackID
                  }),
                  right.timelineStartFrame == playheadFrame,
                  isExactSourceContinuationSeam(left: left, right: right) else {
                continue
            }
            let pair = NLEClipTransitionPair(
                leftClipID: left.id,
                rightClipID: right.id
            )
            return blockedPairs.contains(pair) ? nil : playheadFrame
        }
        return nil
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

}
