import Foundation
import TaptionCoreEngine

/// Immutable, UI-free frame plan consumed by every AVFoundation materializer.
/// Asset loading and mutable track insertion deliberately happen later.
nonisolated struct NLEMultisourceTransitionRenderPlan: Equatable, Sendable {
    nonisolated struct ClipPlacement: Equatable, Sendable {
        let clipID: String
        let lane: Int
        let timelineStartFrame: Int
        let timelineEndFrame: Int
    }

    nonisolated struct EffectPlan: Equatable, Sendable {
        let pair: NLEClipTransitionPair
        let descriptor: NLETransitionEffectDescriptor
        let parameters: [NLETransitionEffectParameter]
    }

    let timelineFPS: Double
    let orderedClips: [AISSProjectMappedClip]
    let timelineFillerState: TaptionTimelineFillerState
    let inputTransitions: [NLEClipTransition]
    let inputTransitionDetails: [NLEClipTransitionDetails]
    let minimumTimelineFrames: Int
    let projection: NLEClipTransitionProjection
    let placements: [ClipPlacement]
    let effects: [EffectPlan]
    let outputTotalFrames: Int

    var placementByClipID: [String: ClipPlacement] {
        Dictionary(
            placements.map { ($0.clipID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    var effectByPair: [NLEClipTransitionPair: EffectPlan] {
        Dictionary(
            effects.map { ($0.pair, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    func matchesInputs(
        clips: [AISSProjectMappedClip],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        timelineFPS: Double,
        minimumTimelineFrames: Int
    ) -> Bool {
        orderedClips
            == NLEMultisourceTransitionRenderPlanner.orderedVideoClips(
                from: clips
            )
            && self.timelineFillerState == timelineFillerState
            && inputTransitions == transitions
            && inputTransitionDetails
                == NLEMultisourceTransitionRenderPlanner.orderedDetails(
                    transitionDetails
                )
            && self.timelineFPS == FrameClockSync.normalizeFPS(timelineFPS)
            && self.minimumTimelineFrames == max(
                0,
                minimumTimelineFrames,
                timelineFillerState.totalFrames
            )
    }
}

nonisolated enum NLEMultisourceTransitionRenderPlanner {
    nonisolated static func makePlan(
        clips: [AISSProjectMappedClip],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        transitions: [NLEClipTransition],
        transitionDetails: [NLEClipTransitionDetails] = [],
        timelineFPS: Double,
        minimumTimelineFrames: Int = 0,
        projection suppliedProjection: NLEClipTransitionProjection? = nil
    ) -> NLEMultisourceTransitionRenderPlan {
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        let ordered = orderedVideoClips(from: clips)
        let orderedTransitionDetails = orderedDetails(transitionDetails)
        let detailsByPair = NLEClipTransitionDetailsResolver
            .failClosedExecutionIndex(
                orderedTransitionDetails,
                matching: transitions
            )
        let normalizedMinimumTimelineFrames = max(
            0,
            minimumTimelineFrames,
            timelineFillerState.totalFrames
        )
        let baseProjection = suppliedProjection
            ?? NLEClipTransitionEngineAdapter.projection(
                clips: ordered,
                transitions: transitions,
                detailsByPair: detailsByPair
            )
        let projection = translating(
            baseProjection,
            by: timelineFillerState.leading?.frameCount ?? 0
        )
        let projectedByID = Dictionary(
            projection.clips.map { ($0.clip.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let placements = ordered.enumerated().compactMap {
            index, clip -> NLEMultisourceTransitionRenderPlan.ClipPlacement? in
            guard let projected = projectedByID[clip.id] else { return nil }
            return .init(
                clipID: clip.id,
                lane: index & 1,
                timelineStartFrame: projected.timelineStartFrame,
                timelineEndFrame: projected.timelineEndFrame
            )
        }
        let effects: [NLEMultisourceTransitionRenderPlan.EffectPlan] =
            projection.acceptedTransitions.compactMap { transition in
            guard let descriptor = NLETransitionEffectDispatch.effectDescriptor(
                for: transition.kind
            ), let parameters = NLETransitionEffectDispatch.resolvedParameters(
                for: transition,
                details: detailsByPair[transition.pair]
            ) else {
                return nil
            }
            return NLEMultisourceTransitionRenderPlan.EffectPlan(
                pair: transition.pair,
                descriptor: descriptor,
                parameters: parameters
            )
            }
        return NLEMultisourceTransitionRenderPlan(
            timelineFPS: fps,
            orderedClips: ordered,
            timelineFillerState: timelineFillerState,
            inputTransitions: transitions,
            inputTransitionDetails: orderedTransitionDetails,
            minimumTimelineFrames: normalizedMinimumTimelineFrames,
            projection: projection,
            placements: placements,
            effects: effects,
            outputTotalFrames: max(
                projection.totalFrames,
                normalizedMinimumTimelineFrames,
                timelineFillerState.totalFrames
            )
        )
    }

    nonisolated static func orderedVideoClips(
        from clips: [AISSProjectMappedClip]
    ) -> [AISSProjectMappedClip] {
        clips
            .filter {
                $0.kind == .video
                    && $0.timelineEndFrame > $0.timelineStartFrame
            }
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
    }

    nonisolated static func orderedDetails(
        _ details: [NLEClipTransitionDetails]
    ) -> [NLEClipTransitionDetails] {
        details.sorted {
            if $0.pair.leftClipID != $1.pair.leftClipID {
                return $0.pair.leftClipID < $1.pair.leftClipID
            }
            return $0.pair.rightClipID < $1.pair.rightClipID
        }
    }

    private nonisolated static func translating(
        _ projection: NLEClipTransitionProjection,
        by frameDelta: Int
    ) -> NLEClipTransitionProjection {
        guard frameDelta > 0 else { return projection }
        return NLEClipTransitionProjection(
            clips: projection.clips.map {
                NLEProjectedTimelineClip(
                    clip: $0.clip,
                    timelineStartFrame: $0.timelineStartFrame + frameDelta,
                    timelineEndFrame: $0.timelineEndFrame + frameDelta
                )
            },
            overlaps: projection.overlaps.map {
                NLEClipTransitionOverlap(
                    transition: $0.transition,
                    timelineStartFrame: $0.timelineStartFrame + frameDelta,
                    timelineEndFrame: $0.timelineEndFrame + frameDelta,
                    editPointFrame: $0.editPointFrame + frameDelta,
                    leftSideFrameCount: $0.leftSideFrameCount,
                    rightSideFrameCount: $0.rightSideFrameCount
                )
            },
            acceptedTransitions: projection.acceptedTransitions,
            unsupportedTransitions: projection.unsupportedTransitions,
            rejectedTransitions: projection.rejectedTransitions,
            totalFrames: projection.totalFrames + frameDelta
        )
    }
}
