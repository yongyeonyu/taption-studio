import Foundation

/// Pure edit-command boundary for Taption's single visible video track.
///
/// The shape follows the Apache-2.0 OpenTimelineIO editorial model without
/// vendoring or linking OpenTimelineIO code. The package-backed adapter owns
/// frame-exact edit execution; this type preserves the app's established API.
nonisolated enum NLESingleVideoTrackEditor {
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
        /// Hides a clip where it stands (FEAT-027). Nothing moves, so the hole is
        /// exactly the clip's own span and the timeline keeps its length.
        /// Reversible with `restore`.
        case markDeleted(clipID: String)
        /// Shows a clip hidden by `markDeleted`.
        case restore(clipID: String)

        var targetClipID: String {
            switch self {
            case .trim(let clipID, _, _, _, _),
                 .addCut(let clipID, _, _),
                 .move(let clipID, _),
                 .moveToIndex(let clipID, _),
                 .delete(let clipID),
                 .markDeleted(let clipID),
                 .restore(let clipID):
                return clipID
            }
        }
    }

    nonisolated enum Outcome: Equatable, Sendable {
        case trimmed(NLEMulticlipTimelinePlanner.ClipAdjustmentResult)
        case cutAdded(NLEMulticlipTimelinePlanner.ClipSplitResult)
        case moved(NLEMulticlipTimelinePlanner.ClipMoveResult)
        case deleted(NLEMulticlipTimelinePlanner.ClipDeletionResult)
        case visibilityChanged(NLEMulticlipTimelinePlanner.ClipVisibilityResult)

        var clips: [AISSProjectMappedClip] {
            switch self {
            case .trimmed(let result): return result.clips
            case .cutAdded(let result): return result.clips
            case .moved(let result): return result.clips
            case .deleted(let result): return result.clips
            case .visibilityChanged(let result): return result.clips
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
        timelineFPS: Double,
        retainingTrimmedFootage: Bool = false
    ) -> Result<Outcome, Failure> {
        NLESingleVideoTrackEngineAdapter.apply(
            command,
            to: clips,
            timelineFPS: timelineFPS,
            retainingTrimmedFootage: retainingTrimmedFootage
        )
    }
}
