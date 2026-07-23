import Foundation

/// Pure edit-command boundary for Taption's single visible video track.
///
/// The shape follows the Apache-2.0 OpenTimelineIO editorial model without
/// vendoring or linking OpenTimelineIO code: an ordered track contains clips,
/// every clip owns a source range and a range in its parent timeline, and an
/// edit produces a new immutable track snapshot. Taption's existing planner
/// remains the frame-accurate implementation; this boundary centralizes the
/// commands and validates the one-video-row invariants before and after them.
nonisolated enum NLESingleVideoTrackEditor {
    nonisolated struct TrackIdentity: Equatable, Hashable, Sendable {
        let id: String
        let type: String
        let order: Int
    }

    nonisolated enum Command: Equatable, Sendable {
        case trim(
            clipID: String,
            edge: NLEMulticlipTimelinePlanner.ClipAdjustmentEdge,
            direction: NLEMulticlipTimelinePlanner.ClipAdjustmentDirection,
            frameDelta: Int,
            minimumFrameCount: Int
        )
        case addCut(clipID: String, timelineFrame: Int, minimumSideFrames: Int)
        case move(clipID: String, direction: NLEMulticlipTimelinePlanner.ClipMoveDirection)
        case moveToIndex(clipID: String, sameTrackIndex: Int)
        case delete(clipID: String)

        var targetClipID: String {
            switch self {
            case .trim(let clipID, _, _, _, _),
                 .addCut(let clipID, _, _),
                 .move(let clipID, _),
                 .moveToIndex(let clipID, _),
                 .delete(let clipID):
                return clipID
            }
        }
    }

    nonisolated enum Outcome: Equatable, Sendable {
        case trimmed(NLEMulticlipTimelinePlanner.ClipAdjustmentResult)
        case cutAdded(NLEMulticlipTimelinePlanner.ClipSplitResult)
        case moved(NLEMulticlipTimelinePlanner.ClipMoveResult)
        case deleted(NLEMulticlipTimelinePlanner.ClipDeletionResult)

        var clips: [AISSProjectMappedClip] {
            switch self {
            case .trimmed(let result): return result.clips
            case .cutAdded(let result): return result.clips
            case .moved(let result): return result.clips
            case .deleted(let result): return result.clips
            }
        }
    }

    nonisolated enum Failure: Error, Equatable, Sendable {
        case noVideoTrack
        case multipleVideoTracks
        case duplicateClipIdentifier
        case targetIsNotVideoClip
        case invalidClipRange
        case overlappingClips
        case operationUnavailable
        case outputInvariantViolation
    }

    nonisolated static func apply(
        _ command: Command,
        to clips: [AISSProjectMappedClip],
        timelineFPS: Double
    ) -> Result<Outcome, Failure> {
        switch validate(clips: clips, targetClipID: command.targetClipID, allowsEmptyVideoTrack: false) {
        case .failure(let failure):
            return .failure(failure)
        case .success:
            break
        }

        let outcome: Outcome?
        switch command {
        case .trim(let clipID, let edge, let direction, let frameDelta, let minimumFrameCount):
            outcome = NLEMulticlipTimelinePlanner.adjustingClip(
                clipID: clipID,
                edge: edge,
                direction: direction,
                frameDelta: frameDelta,
                in: clips,
                timelineFPS: timelineFPS,
                minimumFrameCount: minimumFrameCount
            ).map(Outcome.trimmed)
        case .addCut(let clipID, let timelineFrame, let minimumSideFrames):
            outcome = NLEMulticlipTimelinePlanner.splittingClip(
                targetClipID: clipID,
                at: timelineFrame,
                in: clips,
                timelineFPS: timelineFPS,
                minimumSideFrames: minimumSideFrames
            ).map(Outcome.cutAdded)
        case .move(let clipID, let direction):
            outcome = NLEMulticlipTimelinePlanner.movingClip(
                clipID: clipID,
                direction: direction,
                in: clips,
                timelineFPS: timelineFPS
            ).map(Outcome.moved)
        case .moveToIndex(let clipID, let sameTrackIndex):
            outcome = NLEMulticlipTimelinePlanner.movingClip(
                clipID: clipID,
                toSameTrackIndex: sameTrackIndex,
                in: clips,
                timelineFPS: timelineFPS
            ).map(Outcome.moved)
        case .delete(let clipID):
            outcome = NLEMulticlipTimelinePlanner.deletingClip(
                targetClipID: clipID,
                from: clips,
                timelineFPS: timelineFPS
            ).map(Outcome.deleted)
        }

        guard let outcome else {
            return .failure(.operationUnavailable)
        }
        guard preservesNonVideoItems(before: clips, after: outcome.clips) else {
            return .failure(.outputInvariantViolation)
        }

        let allowsEmptyVideoTrack: Bool
        if case .delete = command {
            allowsEmptyVideoTrack = true
        } else {
            allowsEmptyVideoTrack = false
        }
        switch validate(
            clips: outcome.clips,
            targetClipID: nil,
            allowsEmptyVideoTrack: allowsEmptyVideoTrack
        ) {
        case .success:
            return .success(outcome)
        case .failure:
            return .failure(.outputInvariantViolation)
        }
    }

    private nonisolated static func validate(
        clips: [AISSProjectMappedClip],
        targetClipID: String?,
        allowsEmptyVideoTrack: Bool
    ) -> Result<TrackIdentity?, Failure> {
        guard Set(clips.map(\.id)).count == clips.count else {
            return .failure(.duplicateClipIdentifier)
        }

        let videoClips = clips.filter(isVideoClip)
        if videoClips.isEmpty {
            return allowsEmptyVideoTrack ? .success(nil) : .failure(.noVideoTrack)
        }

        let identities = Set(videoClips.map(trackIdentity))
        guard identities.count == 1, let identity = identities.first else {
            return .failure(.multipleVideoTracks)
        }
        if let targetClipID,
           !videoClips.contains(where: { $0.id == targetClipID }) {
            return .failure(.targetIsNotVideoClip)
        }
        guard videoClips.allSatisfy(hasValidRanges) else {
            return .failure(.invalidClipRange)
        }

        let ordered = videoClips.sorted(by: timelineOrder)
        for (previous, current) in zip(ordered, ordered.dropFirst())
        where previous.timelineEndFrame > current.timelineStartFrame {
            return .failure(.overlappingClips)
        }
        return .success(identity)
    }

    private nonisolated static func isVideoClip(_ clip: AISSProjectMappedClip) -> Bool {
        clip.kind == .video || clip.timelineTrackType == "video"
    }

    private nonisolated static func trackIdentity(_ clip: AISSProjectMappedClip) -> TrackIdentity {
        TrackIdentity(
            id: clip.timelineTrackID,
            type: clip.timelineTrackType,
            order: clip.timelineTrackOrder
        )
    }

    private nonisolated static func hasValidRanges(_ clip: AISSProjectMappedClip) -> Bool {
        clip.timelineStartFrame >= 0
            && clip.timelineEndFrame > clip.timelineStartFrame
            && clip.sourceStartFrame >= 0
            && clip.sourceEndFrame > clip.sourceStartFrame
            && clip.sourceEndFrame <= clip.sourceMediaFrameCount
    }

    private nonisolated static func timelineOrder(
        lhs: AISSProjectMappedClip,
        rhs: AISSProjectMappedClip
    ) -> Bool {
        if lhs.timelineStartFrame == rhs.timelineStartFrame {
            if lhs.timelineEndFrame == rhs.timelineEndFrame {
                return lhs.id < rhs.id
            }
            return lhs.timelineEndFrame < rhs.timelineEndFrame
        }
        return lhs.timelineStartFrame < rhs.timelineStartFrame
    }

    private nonisolated static func preservesNonVideoItems(
        before: [AISSProjectMappedClip],
        after: [AISSProjectMappedClip]
    ) -> Bool {
        let beforeItems = before.filter { !isVideoClip($0) }
        let afterItems = after.filter { !isVideoClip($0) }
        guard beforeItems.count == afterItems.count else { return false }
        let afterByID = Dictionary(uniqueKeysWithValues: afterItems.map { ($0.id, $0) })
        return beforeItems.allSatisfy { afterByID[$0.id] == $0 }
    }
}
