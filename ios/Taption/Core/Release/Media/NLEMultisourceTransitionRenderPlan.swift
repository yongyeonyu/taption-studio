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

    let timelineFPS: Double
    let orderedClips: [AISSProjectMappedClip]
    let timelineFillerState: TaptionTimelineFillerState
    let inputTransitions: [NLEClipTransition]
    let minimumTimelineFrames: Int
    let projection: NLEClipTransitionProjection
    let placements: [ClipPlacement]
    let outputTotalFrames: Int

    var placementByClipID: [String: ClipPlacement] {
        Dictionary(
            placements.map { ($0.clipID, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    func matchesInputs(
        clips: [AISSProjectMappedClip],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        transitions: [NLEClipTransition],
        timelineFPS: Double,
        minimumTimelineFrames: Int
    ) -> Bool {
        orderedClips
            == NLEMultisourceTransitionRenderPlanner.orderedVideoClips(
                from: clips
            )
            && self.timelineFillerState == timelineFillerState
            && inputTransitions == transitions
            && self.timelineFPS == FrameClockSync.normalizeFPS(timelineFPS)
            && self.minimumTimelineFrames == max(0, minimumTimelineFrames)
    }
}

nonisolated enum NLEMultisourceTransitionRenderPlanner {
    nonisolated static func makePlan(
        clips: [AISSProjectMappedClip],
        timelineFillerState: TaptionTimelineFillerState = .empty,
        transitions: [NLEClipTransition],
        timelineFPS: Double,
        minimumTimelineFrames: Int = 0,
        projection suppliedProjection: NLEClipTransitionProjection? = nil
    ) -> NLEMultisourceTransitionRenderPlan {
        let fps = FrameClockSync.normalizeFPS(timelineFPS)
        let ordered = orderedVideoClips(from: clips)
        let normalizedMinimumTimelineFrames = max(0, minimumTimelineFrames)
        let baseProjection = suppliedProjection
            ?? NLEClipTransitionEngineAdapter.projection(
                clips: ordered,
                transitions: transitions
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
        return NLEMultisourceTransitionRenderPlan(
            timelineFPS: fps,
            orderedClips: ordered,
            timelineFillerState: timelineFillerState,
            inputTransitions: transitions,
            minimumTimelineFrames: normalizedMinimumTimelineFrames,
            projection: projection,
            placements: placements,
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
