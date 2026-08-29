import Foundation
import TaptionCoreEngine

/// Pure frame-domain subtitle projection for a transition mutation. IDs,
/// strings and metadata are retained; document/Undo/save effects stay with the
/// caller.
nonisolated enum NLEClipTransitionSubtitleProjector {
    nonisolated struct AdjustmentRebaseResult {
        let adjustmentByPair:
            [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment]
        let converged: Bool
        let iterationCount: Int
    }

    nonisolated static func mutation(
        source: [SubtitleSegment],
        pair: NLEClipTransitionPair,
        beforeTransitions: [NLEClipTransition],
        beforeDetailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails] = [:],
        beforeAdjustments: [NLEClipTransitionSubtitleAdjustment],
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection,
        afterDetailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails] = [:],
        clips: [AISSProjectMappedClip],
        fps: Double,
        alignmentFrame: Int? = nil
    ) -> NLEClipTransitionSubtitleMutationResult {
        let beforeTransition = beforeTransitions.first { $0.pair == pair }
        let afterTransition = after.acceptedTransitions.first { $0.pair == pair }
        if beforeTransition == afterTransition,
           beforeDetailsByPair[pair] == afterDetailsByPair[pair] {
            return NLEClipTransitionSubtitleMutationResult(
                subtitles: source,
                adjustmentByPair: Dictionary(
                    beforeAdjustments.map { ($0.pair, $0) },
                    uniquingKeysWith: { first, _ in first }
                ),
                operation: "no_op",
                adjustmentFrames: 0
            )
        }

        let canonicalSource = canonicalSubtitleSource(
            source,
            adjustments: beforeAdjustments,
            transitionOrder: before.acceptedTransitions,
            fps: fps
        )
        let reprojection = subtitleReprojection(
            canonicalSource: canonicalSource,
            transitions: after.acceptedTransitions,
            detailsByPair: afterDetailsByPair,
            clips: clips,
            fps: fps,
            alignmentPair: pair,
            alignmentFrame: alignmentFrame
        )
        let operation: String
        if beforeTransition == nil {
            operation = "add"
        } else if afterTransition == nil {
            operation = "remove"
        } else {
            operation = "update"
        }
        return NLEClipTransitionSubtitleMutationResult(
            subtitles: reprojection.subtitles,
            adjustmentByPair: reprojection.adjustmentByPair,
            operation: operation,
            adjustmentFrames: operation == "remove"
                ? rightStartDelta(pair: pair, before: before, after: after)
                : editPointDelta(pair: pair, before: before, after: after)
        )
    }

    /// Rebases transition-owned canonical timings after an independent subtitle
    /// edit. Without this step a later dissolve mutation restores the timing
    /// snapshots captured before the move and silently teleports the subtitle.
    ///
    /// A transition adjustment owns the pre-transition timing snapshots used by
    /// a later update or removal. Rebase those snapshots by the exact frame
    /// delta already published by the independent edit. Shift-only legacy
    /// adjustments need no rewrite because restoration subtracts their shift
    /// from the current timing directly.
    nonisolated static func rebasedAdjustments(
        sourceBefore: [SubtitleSegment],
        sourceAfter: [SubtitleSegment],
        transitions _: [NLEClipTransition],
        adjustments: [NLEClipTransitionSubtitleAdjustment],
        clips _: [AISSProjectMappedClip],
        fps: Double
    ) -> AdjustmentRebaseResult {
        guard !adjustments.isEmpty else {
            return AdjustmentRebaseResult(
                adjustmentByPair: [:],
                converged: true,
                iterationCount: 0
            )
        }
        let normalizedFPS = FrameClockSync.normalizeFPS(fps)
        let beforeByID = Dictionary(
            uniqueKeysWithValues: sourceBefore.map { ($0.id, $0) }
        )
        let afterByID = Dictionary(
            uniqueKeysWithValues: sourceAfter.map { ($0.id, $0) }
        )
        let rebased = adjustments.map { adjustment in
            let timings = adjustment.originalSubtitleTimings.map { timing in
                guard let before = beforeByID[timing.segmentID],
                      let after = afterByID[timing.segmentID] else {
                    return timing
                }
                let beforeRange = FrameClockSync.segmentFrameRange(
                    for: before,
                    fps: normalizedFPS
                )
                let afterRange = FrameClockSync.segmentFrameRange(
                    for: after,
                    fps: normalizedFPS
                )
                return NLEClipTransitionSubtitleTimingSnapshot(
                    segmentID: timing.segmentID,
                    startFrame: timing.startFrame
                        + afterRange.lowerBound - beforeRange.lowerBound,
                    endFrame: timing.endFrame
                        + afterRange.upperBound - beforeRange.upperBound
                )
            }
            return NLEClipTransitionSubtitleAdjustment(
                pair: adjustment.pair,
                appliedShiftFrames: adjustment.appliedShiftFrames,
                affectedSubtitleIDs: adjustment.affectedSubtitleIDs,
                originalSubtitleTimings: timings
            )
        }
        return AdjustmentRebaseResult(
            adjustmentByPair: Dictionary(
                rebased.map { ($0.pair, $0) },
                uniquingKeysWith: { _, latest in latest }
            ),
            converged: true,
            iterationCount: 1
        )
    }

    private nonisolated static func canonicalSubtitleSource(
        _ source: [SubtitleSegment],
        adjustments: [NLEClipTransitionSubtitleAdjustment],
        transitionOrder: [NLEClipTransition],
        fps: Double
    ) -> [SubtitleSegment] {
        guard !adjustments.isEmpty else { return source }
        let orderByPair = Dictionary(
            uniqueKeysWithValues: transitionOrder.enumerated().map {
                ($0.element.pair, $0.offset)
            }
        )
        let ordered = adjustments.sorted { lhs, rhs in
            let lhsOrder = orderByPair[lhs.pair] ?? Int.max
            let rhsOrder = orderByPair[rhs.pair] ?? Int.max
            if lhsOrder != rhsOrder { return lhsOrder < rhsOrder }
            if lhs.pair.leftClipID != rhs.pair.leftClipID {
                return lhs.pair.leftClipID < rhs.pair.leftClipID
            }
            return lhs.pair.rightClipID < rhs.pair.rightClipID
        }

        var canonical = source
        for adjustment in ordered.reversed()
        where adjustment.originalSubtitleTimings.isEmpty {
            canonical = NLEClipTransitionSubtitleRemapping.restoring(
                canonical,
                adjustment: adjustment,
                fps: fps
            )
        }

        var timingByID: [UUID: NLEClipTransitionSubtitleTimingSnapshot] = [:]
        for adjustment in ordered {
            for timing in adjustment.originalSubtitleTimings
            where timingByID[timing.segmentID] == nil {
                timingByID[timing.segmentID] = timing
            }
        }
        guard !timingByID.isEmpty, let pair = ordered.first?.pair else {
            return canonical
        }
        return NLEClipTransitionSubtitleRemapping.restoring(
            canonical,
            adjustment: NLEClipTransitionSubtitleAdjustment(
                pair: pair,
                appliedShiftFrames: 0,
                affectedSubtitleIDs: [],
                originalSubtitleTimings: Array(timingByID.values)
            ),
            fps: fps
        )
    }

    private nonisolated static func subtitleReprojection(
        canonicalSource: [SubtitleSegment],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails],
        clips: [AISSProjectMappedClip],
        fps: Double,
        alignmentPair: NLEClipTransitionPair? = nil,
        alignmentFrame: Int? = nil
    ) -> NLEClipTransitionSubtitleReprojectionResult {
        let canonicalTimingByID = Dictionary(
            uniqueKeysWithValues: canonicalSource.map { segment in
                (
                    segment.id,
                    NLEClipTransitionSubtitleTimingSnapshot(
                        segmentID: segment.id,
                        startFrame: signedFrame(for: segment.start, fps: fps),
                        endFrame: signedFrame(for: segment.end, fps: fps)
                    )
                )
            }
        )
        var projected = canonicalSource
        var appliedTransitions: [NLEClipTransition] = []
        var adjustmentByPair:
            [NLEClipTransitionPair: NLEClipTransitionSubtitleAdjustment] = [:]

        for transition in transitions {
            let beforeProjection = NLEClipTransitionEngineAdapter.projection(
                clips: clips,
                transitions: appliedTransitions,
                detailsByPair: detailsByPair
            )
            let nextTransitions = appliedTransitions + [transition]
            let afterProjection = NLEClipTransitionEngineAdapter.projection(
                clips: clips,
                transitions: nextTransitions,
                detailsByPair: detailsByPair
            )
            let remapped = NLEClipTransitionSubtitleRemapping.remap(
                projected,
                pair: transition.pair,
                before: beforeProjection,
                after: afterProjection,
                fps: fps
            )
            let aligned = subtitlesAligningVisualMidpoint(
                sourceBeforeProjection: projected,
                sourceAfterProjection: remapped,
                pair: transition.pair,
                before: beforeProjection,
                after: afterProjection,
                fps: fps,
                targetFrameOverride: transition.pair == alignmentPair
                    ? alignmentFrame
                    : nil
            )
            if let adjustment = NLEClipTransitionSubtitleRemapping.adjustment(
                from: projected,
                to: aligned,
                pair: transition.pair,
                before: beforeProjection,
                after: afterProjection,
                fps: fps
            ) {
                let canonicalTimings = adjustment.originalSubtitleTimings
                    .compactMap { canonicalTimingByID[$0.segmentID] }
                    .sorted { $0.segmentID.uuidString < $1.segmentID.uuidString }
                adjustmentByPair[transition.pair] =
                    NLEClipTransitionSubtitleAdjustment(
                        pair: transition.pair,
                        appliedShiftFrames: adjustment.appliedShiftFrames,
                        affectedSubtitleIDs: adjustment.affectedSubtitleIDs,
                        originalSubtitleTimings: canonicalTimings
                    )
            }
            projected = aligned
            appliedTransitions = nextTransitions
        }
        return NLEClipTransitionSubtitleReprojectionResult(
            subtitles: projected,
            adjustmentByPair: adjustmentByPair
        )
    }

    private nonisolated static func subtitlesAligningVisualMidpoint(
        sourceBeforeProjection: [SubtitleSegment],
        sourceAfterProjection: [SubtitleSegment],
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection,
        fps: Double,
        targetFrameOverride: Int? = nil
    ) -> [SubtitleSegment] {
        guard let referenceFrame = visualMidpointFrame(
                  pair: pair,
                  projection: before
              ) ?? editPointFrame(pair: pair, projection: before),
              let targetFrame = targetFrameOverride
                ?? visualMidpointFrame(pair: pair, projection: after)
                ?? editPointFrame(pair: pair, projection: after),
              let adjacentPair = adjacentSubtitlePair(
                in: sourceBeforeProjection,
                referenceFrame: referenceFrame,
                fps: fps
              ),
              let aligned = SubtitleSeamAlignment.alignedRows(
                in: sourceAfterProjection,
                leftSegmentID: adjacentPair.left,
                rightSegmentID: adjacentPair.right,
                seamFrame: targetFrame,
                fps: fps
              ) else {
            return sourceAfterProjection
        }
        return aligned
    }

    private nonisolated static func visualMidpointFrame(
        pair: NLEClipTransitionPair,
        projection: NLEClipTransitionProjection
    ) -> Int? {
        guard let overlap = projection.overlaps.first(where: {
            $0.transition.pair == pair
        }) else { return nil }
        return overlap.timelineStartFrame + overlap.durationFrames / 2
    }

    private nonisolated static func adjacentSubtitlePair(
        in source: [SubtitleSegment],
        referenceFrame: Int,
        fps: Double
    ) -> (left: UUID, right: UUID)? {
        let ordered = source.filter { !$0.isGap }.sorted { lhs, rhs in
            let lhsRange = FrameClockSync.segmentFrameRange(for: lhs, fps: fps)
            let rhsRange = FrameClockSync.segmentFrameRange(for: rhs, fps: fps)
            if lhsRange.lowerBound == rhsRange.lowerBound {
                return lhs.index < rhs.index
            }
            return lhsRange.lowerBound < rhsRange.lowerBound
        }
        guard ordered.count >= 2 else {
            return nil
        }
        let ranges = ordered.map {
            FrameClockSync.segmentFrameRange(for: $0, fps: fps)
        }
        // Match the frame-native `I` action's containing-cue decision: choose
        // the subtitle boundary nearest the visual seam. The former start-only
        // lookup treated a cue beginning one frame before the playhead as the
        // left cue, then pulled the *following* cue all the way back to the
        // dissolve center. A start-near-playhead cue must instead stay on the
        // right side of the selected seam.
        guard referenceFrame > ranges[0].lowerBound,
              referenceFrame <= ranges[ranges.count - 1].lowerBound else {
            return nil
        }

        var bestLeftOffset: Int?
        var bestDistance = Int.max
        for leftOffset in 0..<(ordered.count - 1) {
            let distance = min(
                abs(ranges[leftOffset].upperBound - referenceFrame),
                abs(ranges[leftOffset + 1].lowerBound - referenceFrame)
            )
            if distance < bestDistance {
                bestDistance = distance
                bestLeftOffset = leftOffset
            }
        }
        guard let bestLeftOffset else { return nil }
        return (
            ordered[bestLeftOffset].id,
            ordered[bestLeftOffset + 1].id
        )
    }

    private nonisolated static func signedFrame(
        for time: TimeInterval,
        fps: Double
    ) -> Int {
        time < 0
            ? -FrameClockSync.frame(for: -time, fps: fps)
            : FrameClockSync.frame(for: time, fps: fps)
    }

    private nonisolated static func editPointFrame(
        pair: NLEClipTransitionPair,
        projection: NLEClipTransitionProjection
    ) -> Int? {
        if let overlap = projection.overlaps.first(where: {
            $0.transition.pair == pair
        }) {
            return overlap.editPointFrame
        }
        return projection.clips.first(where: { $0.clip.id == pair.leftClipID })?
            .timelineEndFrame
    }

    private nonisolated static func editPointDelta(
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection
    ) -> Int {
        guard let beforeFrame = editPointFrame(pair: pair, projection: before),
              let afterFrame = editPointFrame(pair: pair, projection: after) else {
            return 0
        }
        return afterFrame - beforeFrame
    }

    private nonisolated static func rightStartDelta(
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection
    ) -> Int {
        guard let oldStart = before.clips.first(where: {
            $0.clip.id == pair.rightClipID
        })?.timelineStartFrame,
        let newStart = after.clips.first(where: {
            $0.clip.id == pair.rightClipID
        })?.timelineStartFrame else {
            return 0
        }
        return newStart - oldStart
    }
}
