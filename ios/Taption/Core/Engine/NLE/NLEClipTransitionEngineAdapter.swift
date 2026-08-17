import Foundation
import TaptionCoreEngine

/// App-model seam for the UI-free transition planner. Canonical mapped clips
/// stay non-overlapping; only this projection is consumed by playback/export.
nonisolated enum NLEClipTransitionEngineAdapter {
    nonisolated static func projection(
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition]
    ) -> NLEClipTransitionProjection {
        NLEClipTransitionPlanner.project(
            clips: clips.map(packageClip),
            transitions: transitions
        )
    }

    nonisolated static func mutation(
        requested: NLEClipTransition?,
        pair: NLEClipTransitionPair,
        transitions: [NLEClipTransition],
        clips: [AISSProjectMappedClip]
    ) -> NLEClipTransitionMutation {
        NLEClipTransitionPlanner.upserting(
            requested,
            for: pair,
            in: transitions,
            clips: clips.map(packageClip)
        )
    }

    private nonisolated static func packageClip(
        _ clip: AISSProjectMappedClip
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: clip.id,
            trackID: clip.timelineTrackID,
            trackType: clip.timelineTrackType,
            trackOrder: clip.timelineTrackOrder,
            order: clip.order,
            timelineStartFrame: clip.timelineStartFrame,
            timelineEndFrame: clip.timelineEndFrame,
            sourceStartFrame: clip.sourceStartFrame,
            sourceEndFrame: clip.sourceEndFrame,
            sourceMediaFrameCount: clip.sourceMediaFrameCount,
            sourceFPS: clip.fps,
            sourceInstanceID: clip.sourceInstanceID,
            isVideo: clip.isVideoTimelineClip
        )
    }
}

/// Ephemeral magnetic boundaries derived from the same immutable transition
/// projection as playback. They are never written back to project cut
/// metadata, so a dissolve can add start/edit/end snap points without creating
/// ruler handles or persisted cuts.
nonisolated enum NLEClipTransitionSnapCandidateProjection {
    nonisolated static func store(
        base: TimelineCutBoundaryCandidateStore,
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition]
    ) -> TimelineCutBoundaryCandidateStore {
        guard !clips.isEmpty, !transitions.isEmpty else { return base }
        let projection = NLEClipTransitionEngineAdapter.projection(
            clips: clips,
            transitions: transitions
        )
        guard !projection.acceptedTransitions.isEmpty else { return base }

        let projectedByID = Dictionary(
            uniqueKeysWithValues: projection.clips.map { ($0.clip.id, $0) }
        )
        let overlapByRightID = Dictionary(
            uniqueKeysWithValues: projection.overlaps.map {
                ($0.transition.rightClipID, $0)
            }
        )
        let orderedClips = clips
            .filter { $0.timelineEndFrame > $0.timelineStartFrame }
            .sorted(by: AISSProjectMappedClip.timelineOrderPrecedes)
        let canonicalTotal = orderedClips.map(\.timelineEndFrame).max() ?? 0
        let rippleDelta = projection.totalFrames - canonicalTotal
        let resolvedTotalFrames = max(
            projection.totalFrames,
            base.totalFrames + rippleDelta
        )

        func projectedFrame(_ frame: Int) -> Int {
            if let seamClip = orderedClips.first(where: {
                $0.timelineStartFrame == frame
                    && overlapByRightID[$0.id] != nil
            }), let overlap = overlapByRightID[seamClip.id] {
                return overlap.editPointFrame
            }
            if let clip = orderedClips.first(where: {
                frame >= $0.timelineStartFrame && frame < $0.timelineEndFrame
            }), let projected = projectedByID[clip.id] {
                return projected.timelineStartFrame
                    + (frame - clip.timelineStartFrame)
            }
            if frame >= canonicalTotal {
                return frame + rippleDelta
            }
            return frame
        }

        let projectedBase = base.candidates.map { candidate in
            TimelineCutBoundaryCandidate(
                frame: projectedFrame(candidate.frame),
                kind: candidate.kind
            )
        }
        let projectedClipEdges = projection.clips.flatMap { clip in
            [clip.timelineStartFrame, clip.timelineEndFrame].map {
                TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
            }
        }
        let transitionFrames = projection.overlaps.flatMap { overlap in
            [
                overlap.timelineStartFrame,
                overlap.editPointFrame,
                overlap.timelineEndFrame
            ].map {
                TimelineCutBoundaryCandidate(frame: $0, kind: .exact)
            }
        }
        return TimelineCutBoundaryCandidateStore(
            candidates: projectedBase + projectedClipEdges + transitionFrames,
            totalFrames: resolvedTotalFrames
        )
    }
}

/// Frame-only subtitle projection used when one clip-pair transition changes.
/// The document caller owns IDs, undo and persistence. A transition only
/// changes timeline projection: it must never split, duplicate or reindex cues.
nonisolated enum NLEClipTransitionSubtitleRemapping {
    nonisolated static func remap(
        _ source: [SubtitleSegment],
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection,
        fps: Double
    ) -> [SubtitleSegment] {
        guard let oldRightStart = before.clips.first(where: {
            $0.clip.id == pair.rightClipID
        })?.timelineStartFrame,
        let newRightStart = after.clips.first(where: {
            $0.clip.id == pair.rightClipID
        })?.timelineStartFrame else {
            return source
        }
        let rippleDelta = newRightStart - oldRightStart
        return source.map { segment in
            let originalStart = signedFrame(for: segment.start, fps: fps)
            let originalEnd = max(
                originalStart + 1,
                signedFrame(for: segment.end, fps: fps)
            )
            var start = originalStart
            var end = originalEnd

            // A cue touching only the left side remains anchored to the left
            // clip. Every cue that crosses into, or starts on, the right clip
            // follows that clip by the exact projection delta. Moving both
            // edges preserves duration and makes add -> remove byte-stable.
            if originalEnd > oldRightStart {
                start += rippleDelta
                end += rippleDelta
            }
            end = max(start + 1, end)

            return SubtitleSegment(
                id: segment.id,
                index: segment.index,
                start: signedTime(for: start, fps: fps),
                end: signedTime(for: end, fps: fps),
                text: segment.text,
                speaker: segment.speaker,
                speakerLineAssignments: segment.speakerLineAssignments,
                speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                isGap: segment.isGap,
                source: segment.source
            )
        }
    }

    private nonisolated static func signedFrame(
        for time: TimeInterval,
        fps: Double
    ) -> Int {
        time < 0
            ? -FrameClockSync.frame(for: -time, fps: fps)
            : FrameClockSync.frame(for: time, fps: fps)
    }

    private nonisolated static func signedTime(
        for frame: Int,
        fps: Double
    ) -> TimeInterval {
        frame < 0
            ? -FrameClockSync.time(for: -frame, fps: fps)
            : FrameClockSync.time(for: frame, fps: fps)
    }
}
