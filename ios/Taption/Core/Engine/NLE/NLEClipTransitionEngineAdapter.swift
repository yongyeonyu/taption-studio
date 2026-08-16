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

/// Frame-only subtitle projection used when one clip-pair transition changes.
/// The document caller owns IDs, undo and persistence; this helper guarantees
/// the same deterministic ripple/split result for apply, undo tests and reopen.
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
        let transitionEditPoint = after.overlaps.first(where: {
            $0.transition.pair == pair
        })?.editPointFrame
        var result: [SubtitleSegment] = []
        result.reserveCapacity(source.count + 1)
        for segment in source {
            let originalStart = FrameClockSync.frame(for: segment.start, fps: fps)
            let originalEnd = max(
                originalStart + 1,
                FrameClockSync.frame(for: segment.end, fps: fps)
            )
            var start = originalStart
            var end = originalEnd
            if originalStart >= oldRightStart {
                start += rippleDelta
                end += rippleDelta
            } else if originalEnd > oldRightStart {
                end += rippleDelta
            }
            start = max(0, start)
            end = max(start + 1, end)
            if !segment.isGap,
               let editPoint = transitionEditPoint,
               start < editPoint,
               editPoint < end {
                result.append(
                    segment.updatingTiming(
                        startFrame: start,
                        endFrame: editPoint,
                        fps: fps
                    )
                )
                result.append(
                    SubtitleSegment(
                        index: segment.index,
                        start: FrameClockSync.time(for: editPoint, fps: fps),
                        end: FrameClockSync.time(for: end, fps: fps),
                        text: segment.text,
                        speaker: segment.speaker,
                        speakerLineAssignments: segment.speakerLineAssignments,
                        speakerAvatarLinePerformances: segment.speakerAvatarLinePerformances,
                        isGap: false,
                        source: segment.source
                    )
                )
            } else {
                result.append(
                    segment.updatingTiming(startFrame: start, endFrame: end, fps: fps)
                )
            }
        }
        return result.enumerated().map { offset, segment in
            segment.updatingIndex(offset + 1)
        }
    }
}
