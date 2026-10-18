import Foundation
import TaptionCoreEngine

nonisolated struct NLEClipProjectedFrameResolution: Equatable, Sendable {
    let clipID: String
    let projectedFrame: Int
    let canonicalFrame: Int
    let projectedClipStartFrame: Int
    let canonicalClipStartFrame: Int
}

/// Revision identity for one immutable transition projection. The input
/// fingerprint also distinguishes transient previews that intentionally share
/// the committed transition revision.
nonisolated struct NLEClipTransitionProjectionKey: Equatable, Hashable, Sendable {
    let topologyRevision: Int
    let transitionRevision: Int
    let inputFingerprint: UInt64
}

/// One frame-domain result shared by timeline surfaces and media consumers for
/// a single clip/transition input revision.
nonisolated struct NLEClipTransitionProjectionSnapshot: Equatable, Sendable {
    let key: NLEClipTransitionProjectionKey
    let transitions: [NLEClipTransition]
    let detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails]
    let projection: NLEClipTransitionProjection
}

nonisolated enum NLEClipTransitionProjectionSnapshotResolver {
    nonisolated static func resolve(
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails] = [:],
        topologyRevision: Int,
        transitionRevision: Int,
        cached: NLEClipTransitionProjectionSnapshot? = nil
    ) -> NLEClipTransitionProjectionSnapshot {
        let key = NLEClipTransitionProjectionKey(
            topologyRevision: topologyRevision,
            transitionRevision: transitionRevision,
            inputFingerprint: fingerprint(
                clips: clips,
                transitions: transitions,
                detailsByPair: detailsByPair
            )
        )
        if let cached, cached.key == key {
            return cached
        }
        return NLEClipTransitionProjectionSnapshot(
            key: key,
            transitions: transitions,
            detailsByPair: detailsByPair,
            projection: NLEClipTransitionEngineAdapter.projection(
                clips: clips,
                transitions: transitions,
                detailsByPair: detailsByPair
            )
        )
    }

    private nonisolated static func fingerprint(
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails]
    ) -> UInt64 {
        var value: UInt64 = 14_695_981_039_346_656_037
        func combine(_ text: String) {
            for byte in text.utf8 {
                value ^= UInt64(byte)
                value &*= 1_099_511_628_211
            }
            value ^= 0xff
            value &*= 1_099_511_628_211
        }
        for clip in clips {
            combine(clip.id)
            combine(clip.timelineTrackID)
            combine(clip.timelineTrackType)
            combine(String(clip.timelineTrackOrder))
            combine(clip.kind.rawValue)
            combine(String(clip.timelineStartFrame))
            combine(String(clip.timelineEndFrame))
            combine(String(clip.order))
        }
        for transition in transitions {
            combine(transition.leftClipID)
            combine(transition.rightClipID)
            combine(transition.kind.rawValue)
            combine(transition.audioMode.rawValue)
            combine(String(transition.durationFrames))
        }
        for details in detailsByPair.values.sorted(by: {
            if $0.pair.leftClipID != $1.pair.leftClipID {
                return $0.pair.leftClipID < $1.pair.leftClipID
            }
            return $0.pair.rightClipID < $1.pair.rightClipID
        }) {
            combine(details.pair.leftClipID)
            combine(details.pair.rightClipID)
            combine(String(details.schemaVersion))
            combine(details.kind.rawValue)
            combine(String(details.framesBeforeEditPoint))
            combine(String(details.framesAfterEditPoint))
            for parameter in details.parameters {
                combine(parameter.key)
                combine(parameter.value)
            }
        }
        return value
    }
}

/// App-model seam for the UI-free transition planner. Canonical mapped clips
/// stay non-overlapping; only this projection is consumed by playback/export.
nonisolated enum NLEClipTransitionEngineAdapter {
    typealias Transition = NLEClipTransition

    /// Adapter seam for app callers outside `Core/Engine` that only need the
    /// package's canonical pair-index validation.
    nonisolated static func validatedDetailsIndex(
        _ details: [NLEClipTransitionDetails],
        matching transitions: [NLEClipTransition]
    ) -> [NLEClipTransitionPair: NLEClipTransitionDetails]? {
        NLEClipTransitionDetailsResolver.validatedIndex(details, matching: transitions)
    }

    nonisolated static func projection(
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition]
    ) -> NLEClipTransitionProjection {
        projection(clips: clips, transitions: transitions, detailsByPair: [:])
    }

    nonisolated static func projection(
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails]
    ) -> NLEClipTransitionProjection {
        NLEClipTransitionPlanner.project(
            clips: clips.map(packageClip),
            transitions: transitions,
            detailsByPair: detailsByPair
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

    /// Resolves a visible/project frame back into the canonical non-overlap
    /// clip domain used by the single-track editor. Transition overlap frames
    /// are intentionally unavailable because a dissolve cannot be cut again.
    nonisolated static func canonicalFrameResolution(
        atProjectedFrame projectedFrame: Int,
        preferredClipID: String? = nil,
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails] = [:]
    ) -> NLEClipProjectedFrameResolution? {
        guard projectedFrame >= 0 else { return nil }
        let projection = projection(
            clips: clips,
            transitions: transitions,
            detailsByPair: detailsByPair
        )
        guard !projection.overlaps.contains(where: {
            $0.timelineStartFrame <= projectedFrame
                && projectedFrame < $0.timelineEndFrame
        }) else {
            return nil
        }
        let spanning = projection.clips.filter {
            $0.timelineStartFrame <= projectedFrame
                && projectedFrame < $0.timelineEndFrame
        }
        let projectedClip = preferredClipID.flatMap { preferredID in
            spanning.first(where: { $0.clip.id == preferredID })
        } ?? spanning.first
        guard let projectedClip else { return nil }
        return NLEClipProjectedFrameResolution(
            clipID: projectedClip.clip.id,
            projectedFrame: projectedFrame,
            canonicalFrame: projectedClip.clip.timelineStartFrame
                + (projectedFrame - projectedClip.timelineStartFrame),
            projectedClipStartFrame: projectedClip.timelineStartFrame,
            canonicalClipStartFrame: projectedClip.clip.timelineStartFrame
        )
    }

    /// Maps a canonical clip-local frame back to the presentation projection.
    /// The inclusive end is useful for a newly-created hard-cut seam.
    nonisolated static func projectedFrame(
        forCanonicalFrame canonicalFrame: Int,
        clipID: String,
        clips: [AISSProjectMappedClip],
        transitions: [NLEClipTransition],
        detailsByPair: [NLEClipTransitionPair: NLEClipTransitionDetails] = [:]
    ) -> Int? {
        let projection = projection(
            clips: clips,
            transitions: transitions,
            detailsByPair: detailsByPair
        )
        guard let projectedClip = projection.clips.first(where: {
            $0.clip.id == clipID
        }), canonicalFrame >= projectedClip.clip.timelineStartFrame,
        canonicalFrame <= projectedClip.clip.timelineEndFrame else {
            return nil
        }
        return projectedClip.timelineStartFrame
            + (canonicalFrame - projectedClip.clip.timelineStartFrame)
    }

    /// A split keeps the original ID on the left half and assigns a stable new
    /// ID to the right half. Incoming transitions therefore stay attached to
    /// the original ID, while an outgoing transition follows the new right
    /// half. No transition is ever synthesized for the new internal seam.
    nonisolated static func retargetingTransitionsAfterSplit(
        originalClipID: String,
        rightClipID: String,
        transitions: [NLEClipTransition]
    ) -> [NLEClipTransition] {
        transitions.map { transition in
            guard transition.leftClipID == originalClipID else {
                return transition
            }
            return NLEClipTransition(
                leftClipID: rightClipID,
                rightClipID: transition.rightClipID,
                kind: transition.kind,
                audioMode: transition.audioMode,
                durationFrames: transition.durationFrames
            )
        }
    }

    nonisolated static func retargetingSubtitleAdjustmentsAfterSplit(
        originalClipID: String,
        rightClipID: String,
        adjustments: [NLEClipTransitionSubtitleAdjustment]
    ) -> [NLEClipTransitionSubtitleAdjustment] {
        adjustments.map { adjustment in
            guard adjustment.pair.leftClipID == originalClipID else {
                return adjustment
            }
            return NLEClipTransitionSubtitleAdjustment(
                pair: NLEClipTransitionPair(
                    leftClipID: rightClipID,
                    rightClipID: adjustment.pair.rightClipID
                ),
                appliedShiftFrames: adjustment.appliedShiftFrames,
                affectedSubtitleIDs: adjustment.affectedSubtitleIDs,
                originalSubtitleTimings: adjustment.originalSubtitleTimings
            )
        }
    }

    nonisolated static func retargetingDetailsAfterSplit(
        originalClipID: String,
        rightClipID: String,
        details: [NLEClipTransitionDetails]
    ) -> [NLEClipTransitionDetails] {
        details.map { detail in
            guard detail.pair.leftClipID == originalClipID else {
                return detail
            }
            return NLEClipTransitionDetails(
                schemaVersion: detail.schemaVersion,
                pair: NLEClipTransitionPair(
                    leftClipID: rightClipID,
                    rightClipID: detail.pair.rightClipID
                ),
                kind: detail.kind,
                framesBeforeEditPoint: detail.framesBeforeEditPoint,
                framesAfterEditPoint: detail.framesAfterEditPoint,
                parameters: detail.parameters
            )
        }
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
        transitions: [NLEClipTransition],
        projection explicitProjection: NLEClipTransitionProjection? = nil
    ) -> TimelineCutBoundaryCandidateStore {
        guard !clips.isEmpty, !transitions.isEmpty else { return base }
        let projection = explicitProjection
            ?? NLEClipTransitionEngineAdapter.projection(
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
                kind: candidate.kind,
                origin: candidate.origin
            )
        }
        // An explicit silence cut must retain its origin when a projected clip
        // edge lands on the same frame. Otherwise the synthetic manual edge
        // wins deduplication and silently re-enables subtitle auto-snap.
        let explicitExactFrames = Set(projectedBase.compactMap { candidate in
            candidate.kind == .exact ? candidate.frame : nil
        })
        let projectedClipEdges = projection.clips.flatMap { clip in
            [clip.timelineStartFrame, clip.timelineEndFrame]
                .filter { !explicitExactFrames.contains($0) }.map {
                TimelineCutBoundaryCandidate(frame: $0, kind: .exact, origin: .manual)
            }
        }
        let transitionFrames = projection.overlaps.flatMap { overlap in
            [
                overlap.timelineStartFrame,
                overlap.editPointFrame,
                overlap.timelineEndFrame
            ].filter { !explicitExactFrames.contains($0) }.map {
                TimelineCutBoundaryCandidate(frame: $0, kind: .exact, origin: .manual)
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

    nonisolated static func adjustment(
        from source: [SubtitleSegment],
        to remapped: [SubtitleSegment],
        pair: NLEClipTransitionPair,
        before: NLEClipTransitionProjection,
        after: NLEClipTransitionProjection,
        fps: Double
    ) -> NLEClipTransitionSubtitleAdjustment? {
        guard source.count == remapped.count,
              let oldRightStart = before.clips.first(where: {
                  $0.clip.id == pair.rightClipID
              })?.timelineStartFrame,
              let newRightStart = after.clips.first(where: {
                  $0.clip.id == pair.rightClipID
              })?.timelineStartFrame else {
            return nil
        }
        let appliedShiftFrames = newRightStart - oldRightStart
        let remappedByID = Dictionary(
            remapped.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let affectedIDs = source.compactMap { segment -> UUID? in
            guard let updated = remappedByID[segment.id] else { return nil }
            let sourceStart = signedFrame(for: segment.start, fps: fps)
            let sourceEnd = signedFrame(for: segment.end, fps: fps)
            let updatedStart = signedFrame(for: updated.start, fps: fps)
            let updatedEnd = signedFrame(for: updated.end, fps: fps)
            return updatedStart - sourceStart == appliedShiftFrames
                    && updatedEnd - sourceEnd == appliedShiftFrames
                ? segment.id
                : nil
        }
        let originalSubtitleTimings = source.compactMap { segment ->
            NLEClipTransitionSubtitleTimingSnapshot? in
            guard let updated = remappedByID[segment.id] else { return nil }
            let sourceStart = signedFrame(for: segment.start, fps: fps)
            let sourceEnd = signedFrame(for: segment.end, fps: fps)
            let updatedStart = signedFrame(for: updated.start, fps: fps)
            let updatedEnd = signedFrame(for: updated.end, fps: fps)
            guard sourceStart != updatedStart || sourceEnd != updatedEnd else {
                return nil
            }
            return NLEClipTransitionSubtitleTimingSnapshot(
                segmentID: segment.id,
                startFrame: sourceStart,
                endFrame: sourceEnd
            )
        }
        guard !affectedIDs.isEmpty || !originalSubtitleTimings.isEmpty else {
            return nil
        }
        return NLEClipTransitionSubtitleAdjustment(
            pair: pair,
            appliedShiftFrames: appliedShiftFrames,
            affectedSubtitleIDs: affectedIDs.sorted {
                $0.uuidString < $1.uuidString
            },
            originalSubtitleTimings: originalSubtitleTimings.sorted {
                $0.segmentID.uuidString < $1.segmentID.uuidString
            }
        )
    }

    nonisolated static func restoring(
        _ source: [SubtitleSegment],
        adjustment: NLEClipTransitionSubtitleAdjustment,
        fps: Double
    ) -> [SubtitleSegment] {
        let affectedIDs = Set(adjustment.affectedSubtitleIDs)
        let originalTimingByID = Dictionary(
            uniqueKeysWithValues: adjustment.originalSubtitleTimings.map {
                ($0.segmentID, $0)
            }
        )
        return source.map { segment in
            let start: Int
            let end: Int
            if let originalTiming = originalTimingByID[segment.id] {
                start = originalTiming.startFrame
                end = originalTiming.endFrame
            } else if adjustment.appliedShiftFrames != 0,
                      affectedIDs.contains(segment.id) {
                start = signedFrame(for: segment.start, fps: fps)
                    - adjustment.appliedShiftFrames
                end = max(
                    start + 1,
                    signedFrame(for: segment.end, fps: fps)
                        - adjustment.appliedShiftFrames
                )
            } else {
                return segment
            }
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

nonisolated struct NLEClipTransitionSubtitleTimingSnapshot: Codable, Equatable, Sendable {
    let segmentID: UUID
    let startFrame: Int
    let endFrame: Int
}

nonisolated struct NLEClipTransitionSubtitleAdjustment: Codable, Equatable, Sendable {
    let pair: NLEClipTransitionPair
    let appliedShiftFrames: Int
    let affectedSubtitleIDs: [UUID]
    let originalSubtitleTimings: [NLEClipTransitionSubtitleTimingSnapshot]

    init(
        pair: NLEClipTransitionPair,
        appliedShiftFrames: Int,
        affectedSubtitleIDs: [UUID],
        originalSubtitleTimings: [NLEClipTransitionSubtitleTimingSnapshot] = []
    ) {
        self.pair = pair
        self.appliedShiftFrames = appliedShiftFrames
        self.affectedSubtitleIDs = affectedSubtitleIDs
        self.originalSubtitleTimings = originalSubtitleTimings
    }

    private enum CodingKeys: String, CodingKey {
        case pair
        case appliedShiftFrames
        case affectedSubtitleIDs
        case originalSubtitleTimings
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pair = try container.decode(NLEClipTransitionPair.self, forKey: .pair)
        appliedShiftFrames = try container.decode(Int.self, forKey: .appliedShiftFrames)
        affectedSubtitleIDs = try container.decode(
            [UUID].self,
            forKey: .affectedSubtitleIDs
        )
        originalSubtitleTimings = try container.decodeIfPresent(
            [NLEClipTransitionSubtitleTimingSnapshot].self,
            forKey: .originalSubtitleTimings
        ) ?? []
    }
}
