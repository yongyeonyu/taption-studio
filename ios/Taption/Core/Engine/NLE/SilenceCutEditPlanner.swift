import Foundation
import TaptionCoreEngine

nonisolated struct SilenceCutEditPlan: Sendable {
    let clips: [NLETimelineClip]
    let splitFrames: [Int]
    let removedRanges: [Range<Int>]
    let joinFrames: [Int]
    let removedFrameCount: Int
}

nonisolated enum SilenceCutEditPlannerError: Error, Equatable {
    case unsupportedTrack
    case invalidBoundary
    case invalidDeletion
    case wouldRemoveAllMedia
}

/// Plans every split and optional ripple deletion off the main actor. The
/// caller publishes this immutable result once through its normal Undo owner.
nonisolated enum SilenceCutEditPlanner {
    static func plan(
        clips original: [NLETimelineClip],
        silenceRanges: [Range<Int>],
        totalFrames: Int,
        fps: Double,
        autoDelete: Bool
    ) throws -> SilenceCutEditPlan {
        guard !original.isEmpty, original.allSatisfy(\.isVideo) else {
            throw SilenceCutEditPlannerError.unsupportedTrack
        }
        guard silenceRanges.allSatisfy({
            $0.lowerBound >= 0 && $0.upperBound <= totalFrames
                && $0.lowerBound < $0.upperBound
        }) else {
            throw SilenceCutEditPlannerError.invalidBoundary
        }
        let boundaries = SilenceCutFramePolicy.boundaryFrames(
            for: silenceRanges, totalFrames: totalFrames
        )
        var clips = original
        for frame in boundaries {
            try Task.checkCancellation()
            guard let containing = clips.first(where: {
                $0.timelineStartFrame < frame && frame < $0.timelineEndFrame
            }) else {
                // A previously existing clip edge is already a valid split.
                guard clips.contains(where: {
                    $0.timelineStartFrame == frame || $0.timelineEndFrame == frame
                }) else { throw SilenceCutEditPlannerError.invalidBoundary }
                continue
            }
            guard case let .success(.cutAdded(result)) = NLESingleVideoTrackEngineAdapter.applyPackaged(
                .addCut(clipID: containing.id, timelineFrame: frame, minimumSideFrames: 1),
                to: clips,
                timelineFPS: fps
            ) else {
                throw SilenceCutEditPlannerError.invalidBoundary
            }
            clips = result.clips
        }

        guard autoDelete else {
            return SilenceCutEditPlan(
                clips: clips, splitFrames: boundaries, removedRanges: [],
                joinFrames: [], removedFrameCount: 0
            )
        }
        let targets = clips.filter { clip in
            silenceRanges.contains { range in
                clip.timelineStartFrame >= range.lowerBound
                    && clip.timelineEndFrame <= range.upperBound
            }
        }.sorted { $0.timelineStartFrame > $1.timelineStartFrame }
        let survivorCount = clips.count - targets.count
        guard targets.reduce(0, { $0 + $1.timelineFrameCount })
                == silenceRanges.reduce(0, { $0 + $1.count }) else {
            throw SilenceCutEditPlannerError.invalidDeletion
        }
        guard survivorCount > 0 else {
            throw SilenceCutEditPlannerError.wouldRemoveAllMedia
        }
        for target in targets {
            try Task.checkCancellation()
            guard case let .success(.deleted(result)) = NLESingleVideoTrackEngineAdapter.applyPackaged(
                .delete(clipID: target.id), to: clips, timelineFPS: fps
            ) else {
                throw SilenceCutEditPlannerError.invalidDeletion
            }
            clips = result.clips
        }
        let orderedRanges = silenceRanges.sorted { $0.lowerBound < $1.lowerBound }
        var removedBefore = 0
        var joinFrames: [Int] = []
        for range in orderedRanges {
            let joinFrame = range.lowerBound - removedBefore
            removedBefore += range.count
            if joinFrame > 0 && joinFrame < totalFrames - removedBefore {
                joinFrames.append(joinFrame)
            }
        }
        return SilenceCutEditPlan(
            clips: clips,
            splitFrames: boundaries,
            removedRanges: orderedRanges,
            joinFrames: joinFrames,
            removedFrameCount: removedBefore
        )
    }

    static func survivingFrame(_ frame: Int, removedRanges: [Range<Int>]) -> Int? {
        var removedBefore = 0
        for range in removedRanges {
            if frame > range.lowerBound && frame < range.upperBound { return nil }
            if range.upperBound <= frame { removedBefore += range.count }
        }
        return frame - removedBefore
    }

    static func playbackFrame(
        afterRemoving removedRanges: [Range<Int>],
        previousFrame: Int,
        remainingFrames: Int
    ) -> Int {
        guard remainingFrames > 0 else { return 0 }
        let retainedFrame = survivingFrame(previousFrame, removedRanges: removedRanges)
            ?? removedRanges.first(where: { $0.contains(previousFrame) })
                .flatMap { survivingFrame($0.lowerBound, removedRanges: removedRanges) }
            ?? previousFrame
        return min(max(0, retainedFrame), remainingFrames - 1)
    }
}
