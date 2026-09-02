import Foundation

@frozen
public struct TaptionEditingDocumentIdentity: Equatable, Sendable {
    public let generationID: String
    public let revision: Int

    public init(generationID: String, revision: Int) {
        self.generationID = generationID
        self.revision = revision
    }
}

@frozen
public struct TaptionEditingCommandLimits: Equatable, Sendable {
    public let maximumOperationCount: Int
    public let maximumOperationsPerTarget: Int
    public let maximumClipCount: Int

    public init(
        maximumOperationCount: Int = 64,
        maximumOperationsPerTarget: Int = 8,
        maximumClipCount: Int = 10_000
    ) {
        self.maximumOperationCount = maximumOperationCount
        self.maximumOperationsPerTarget = maximumOperationsPerTarget
        self.maximumClipCount = maximumClipCount
    }
}

@frozen
public struct TaptionEditingSnapshot: Equatable, Sendable {
    public let identity: TaptionEditingDocumentIdentity
    public let clips: [NLETimelineClip]
    public let timelineFPS: Double
    public let lockedClipIDs: Set<String>

    public init(
        identity: TaptionEditingDocumentIdentity,
        clips: [NLETimelineClip],
        timelineFPS: Double,
        lockedClipIDs: Set<String> = []
    ) {
        self.identity = identity
        self.clips = clips
        self.timelineFPS = timelineFPS
        self.lockedClipIDs = lockedClipIDs
    }
}

@frozen
public struct TaptionEditingCommandBatch: Equatable, Sendable {
    public let batchID: String
    public let expectedIdentity: TaptionEditingDocumentIdentity
    public let commands: [NLESingleVideoTrackCommand]

    public init(
        batchID: String,
        expectedIdentity: TaptionEditingDocumentIdentity,
        commands: [NLESingleVideoTrackCommand]
    ) {
        self.batchID = batchID
        self.expectedIdentity = expectedIdentity
        self.commands = commands
    }
}

@frozen
public struct TaptionEditingClipFrameRange: Equatable, Sendable {
    public let timelineStartFrame: Int
    public let timelineEndFrame: Int
    public let sourceStartFrame: Int
    public let sourceEndFrame: Int

    public init(clip: NLETimelineClip) {
        timelineStartFrame = clip.timelineStartFrame
        timelineEndFrame = clip.timelineEndFrame
        sourceStartFrame = clip.sourceStartFrame
        sourceEndFrame = clip.sourceEndFrame
    }
}

@frozen
public struct TaptionEditingClipChange: Equatable, Sendable {
    public let clipID: String
    public let before: TaptionEditingClipFrameRange?
    public let after: TaptionEditingClipFrameRange?

    public init(
        clipID: String,
        before: TaptionEditingClipFrameRange?,
        after: TaptionEditingClipFrameRange?
    ) {
        self.clipID = clipID
        self.before = before
        self.after = after
    }
}

@frozen
public struct TaptionEditingChangeReceipt: Equatable, Sendable {
    public let batchID: String
    public let sourceIdentity: TaptionEditingDocumentIdentity
    public let resultIdentity: TaptionEditingDocumentIdentity
    public let affectedClipIDs: [String]
    public let createdClipIDs: [String]
    public let removedClipIDs: [String]
    public let shiftedClipIDs: [String]
    public let changes: [TaptionEditingClipChange]
    public let isNoOp: Bool

    public init(
        batchID: String,
        sourceIdentity: TaptionEditingDocumentIdentity,
        resultIdentity: TaptionEditingDocumentIdentity,
        affectedClipIDs: [String],
        createdClipIDs: [String],
        removedClipIDs: [String],
        shiftedClipIDs: [String],
        changes: [TaptionEditingClipChange],
        isNoOp: Bool
    ) {
        self.batchID = batchID
        self.sourceIdentity = sourceIdentity
        self.resultIdentity = resultIdentity
        self.affectedClipIDs = affectedClipIDs
        self.createdClipIDs = createdClipIDs
        self.removedClipIDs = removedClipIDs
        self.shiftedClipIDs = shiftedClipIDs
        self.changes = changes
        self.isNoOp = isNoOp
    }
}

@frozen
public struct TaptionEditingProposal: Equatable, Sendable {
    public let batchID: String
    public let sourceIdentity: TaptionEditingDocumentIdentity
    public let sourceClips: [NLETimelineClip]
    public let sourceTimelineFPS: Double
    public let sourceLockedClipIDs: Set<String>
    public let proposedClips: [NLETimelineClip]
    public let receipt: TaptionEditingChangeReceipt

    public init(
        batchID: String,
        sourceIdentity: TaptionEditingDocumentIdentity,
        sourceClips: [NLETimelineClip],
        sourceTimelineFPS: Double,
        sourceLockedClipIDs: Set<String>,
        proposedClips: [NLETimelineClip],
        receipt: TaptionEditingChangeReceipt
    ) {
        self.batchID = batchID
        self.sourceIdentity = sourceIdentity
        self.sourceClips = sourceClips
        self.sourceTimelineFPS = sourceTimelineFPS
        self.sourceLockedClipIDs = sourceLockedClipIDs
        self.proposedClips = proposedClips
        self.receipt = receipt
    }
}

public enum TaptionEditingCommandRejection: Error, Equatable, Sendable {
    case invalidBatchIdentity
    case invalidSnapshot
    case staleDocument
    case operationBudgetExceeded
    case clipBudgetExceeded
    case targetRepetitionBudgetExceeded(clipID: String)
    case lockedClip(clipID: String)
    case cancelled
    case revisionOverflow
    case engine(NLESingleVideoTrackFailure)
}

public enum TaptionEditingCommandPlan: Equatable, Sendable {
    case proposal(TaptionEditingProposal)
    case rejected(TaptionEditingCommandRejection)
}

public enum TaptionEditingProposalAcceptance: Equatable, Sendable {
    case accepted(snapshot: TaptionEditingSnapshot, receipt: TaptionEditingChangeReceipt)
    case rejected(TaptionEditingCommandRejection)
}

/// Bounded, zero-mutation planning over the existing frame-exact NLE owner.
///
/// This type deliberately has no transport, persistence or app publication.
/// The app may accept one exact proposal through its existing Undo/save owner.
public enum TaptionEditingCommandPlanner {
    public static func plan(
        _ batch: TaptionEditingCommandBatch,
        against snapshot: TaptionEditingSnapshot,
        limits: TaptionEditingCommandLimits = TaptionEditingCommandLimits(),
        isCancelled: @Sendable () -> Bool = { false }
    ) -> TaptionEditingCommandPlan {
        guard validBatchID(batch.batchID) else {
            return .rejected(.invalidBatchIdentity)
        }
        guard valid(snapshot: snapshot, limits: limits) else {
            return .rejected(.invalidSnapshot)
        }
        guard batch.expectedIdentity == snapshot.identity else {
            return .rejected(.staleDocument)
        }
        guard batch.commands.count <= limits.maximumOperationCount else {
            return .rejected(.operationBudgetExceeded)
        }
        guard !isCancelled() else { return .rejected(.cancelled) }

        var perTargetCounts: [String: Int] = [:]
        perTargetCounts.reserveCapacity(batch.commands.count)
        for command in batch.commands {
            let targetID = command.targetClipID
            guard !targetID.isEmpty else {
                return .rejected(.invalidSnapshot)
            }
            let nextCount = (perTargetCounts[targetID] ?? 0) + 1
            guard nextCount <= limits.maximumOperationsPerTarget else {
                return .rejected(.targetRepetitionBudgetExceeded(clipID: targetID))
            }
            perTargetCounts[targetID] = nextCount
            guard !snapshot.lockedClipIDs.contains(targetID) else {
                return .rejected(.lockedClip(clipID: targetID))
            }
        }

        var proposedClips = snapshot.clips
        for command in batch.commands {
            guard !isCancelled() else { return .rejected(.cancelled) }
            switch NLESingleVideoTrackEngine.apply(
                command,
                to: proposedClips,
                timelineFPS: snapshot.timelineFPS
            ) {
            case .success(let outcome):
                guard outcome.clips.count <= limits.maximumClipCount else {
                    return .rejected(.clipBudgetExceeded)
                }
                proposedClips = outcome.clips
            case .failure(let failure):
                return .rejected(.engine(failure))
            }
        }
        guard !isCancelled() else { return .rejected(.cancelled) }

        let sourceByID = Dictionary(
            uniqueKeysWithValues: snapshot.clips.map { ($0.id, $0) }
        )
        let proposedByID = Dictionary(
            uniqueKeysWithValues: proposedClips.map { ($0.id, $0) }
        )
        if let changedLockedID = snapshot.lockedClipIDs.sorted().first(where: {
            sourceByID[$0] != proposedByID[$0]
        }) {
            return .rejected(.lockedClip(clipID: changedLockedID))
        }

        guard let receipt = makeReceipt(
            batchID: batch.batchID,
            sourceIdentity: snapshot.identity,
            before: snapshot.clips,
            after: proposedClips
        ) else {
            return .rejected(.revisionOverflow)
        }
        return .proposal(TaptionEditingProposal(
            batchID: batch.batchID,
            sourceIdentity: snapshot.identity,
            sourceClips: snapshot.clips,
            sourceTimelineFPS: snapshot.timelineFPS,
            sourceLockedClipIDs: snapshot.lockedClipIDs,
            proposedClips: proposedClips,
            receipt: receipt
        ))
    }

    public static func accept(
        _ proposal: TaptionEditingProposal,
        against currentSnapshot: TaptionEditingSnapshot
    ) -> TaptionEditingProposalAcceptance {
        guard proposal.sourceIdentity == currentSnapshot.identity,
              proposal.sourceClips == currentSnapshot.clips,
              proposal.sourceTimelineFPS == currentSnapshot.timelineFPS,
              proposal.sourceLockedClipIDs == currentSnapshot.lockedClipIDs else {
            return .rejected(.staleDocument)
        }
        guard validBatchID(proposal.batchID),
              proposal.receipt.batchID == proposal.batchID else {
            return .rejected(.invalidBatchIdentity)
        }
        guard valid(snapshot: currentSnapshot, limits: unboundedValidationLimits),
              valid(
                snapshot: TaptionEditingSnapshot(
                    identity: proposal.receipt.resultIdentity,
                    clips: proposal.proposedClips,
                    timelineFPS: proposal.sourceTimelineFPS,
                    lockedClipIDs: proposal.sourceLockedClipIDs
                ),
                limits: unboundedValidationLimits
              ),
              let expectedReceipt = makeReceipt(
                batchID: proposal.batchID,
                sourceIdentity: proposal.sourceIdentity,
                before: proposal.sourceClips,
                after: proposal.proposedClips
              ),
              proposal.receipt == expectedReceipt else {
            return .rejected(.invalidSnapshot)
        }
        let sourceByID = Dictionary(
            uniqueKeysWithValues: proposal.sourceClips.map { ($0.id, $0) }
        )
        let proposedByID = Dictionary(
            uniqueKeysWithValues: proposal.proposedClips.map { ($0.id, $0) }
        )
        if let changedLockedID = proposal.sourceLockedClipIDs.sorted().first(where: {
            sourceByID[$0] != proposedByID[$0]
        }) {
            return .rejected(.lockedClip(clipID: changedLockedID))
        }
        return .accepted(
            snapshot: TaptionEditingSnapshot(
                identity: proposal.receipt.resultIdentity,
                clips: proposal.proposedClips,
                timelineFPS: proposal.sourceTimelineFPS,
                lockedClipIDs: proposal.sourceLockedClipIDs
            ),
            receipt: proposal.receipt
        )
    }

    private static let unboundedValidationLimits = TaptionEditingCommandLimits(
        maximumOperationCount: Int.max,
        maximumOperationsPerTarget: Int.max,
        maximumClipCount: Int.max
    )

    private static func validBatchID(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func valid(
        snapshot: TaptionEditingSnapshot,
        limits: TaptionEditingCommandLimits
    ) -> Bool {
        guard !snapshot.identity.generationID
                .trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              snapshot.identity.revision >= 0,
              snapshot.timelineFPS.isFinite,
              snapshot.timelineFPS > 0,
              limits.maximumOperationCount >= 0,
              limits.maximumOperationsPerTarget > 0,
              limits.maximumClipCount > 0,
              snapshot.clips.count <= limits.maximumClipCount else {
            return false
        }

        var identifiers = Set<String>()
        identifiers.reserveCapacity(snapshot.clips.count)
        var videoClips: [NLETimelineClip] = []
        videoClips.reserveCapacity(snapshot.clips.count)
        var videoTrack: NLETrackIdentity?
        for clip in snapshot.clips {
            guard !clip.id.isEmpty,
                  identifiers.insert(clip.id).inserted,
                  clip.timelineStartFrame >= 0,
                  clip.timelineEndFrame > clip.timelineStartFrame,
                  clip.sourceStartFrame >= 0,
                  clip.sourceEndFrame > clip.sourceStartFrame,
                  clip.sourceEndFrame <= clip.sourceMediaFrameCount,
                  clip.sourceFPS.isFinite,
                  clip.sourceFPS > 0 else {
                return false
            }
            guard clip.isVideo else { continue }
            if let videoTrack, videoTrack != clip.trackIdentity { return false }
            videoTrack = clip.trackIdentity
            videoClips.append(clip)
        }
        guard snapshot.lockedClipIDs.isSubset(of: identifiers) else {
            return false
        }
        videoClips.sort(by: NLETimelineIndex.timelineOrder)
        return zip(videoClips, videoClips.dropFirst()).allSatisfy {
            $0.timelineEndFrame <= $1.timelineStartFrame
        }
    }

    private static func makeReceipt(
        batchID: String,
        sourceIdentity: TaptionEditingDocumentIdentity,
        before: [NLETimelineClip],
        after: [NLETimelineClip]
    ) -> TaptionEditingChangeReceipt? {
        let beforeByID = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        let afterByID = Dictionary(uniqueKeysWithValues: after.map { ($0.id, $0) })
        let beforeIDs = Set(beforeByID.keys)
        let afterIDs = Set(afterByID.keys)
        let created = afterIDs.subtracting(beforeIDs).sorted()
        let removed = beforeIDs.subtracting(afterIDs).sorted()
        let changed = beforeIDs.intersection(afterIDs)
            .filter { beforeByID[$0] != afterByID[$0] }
            .sorted()
        let affected = Array(Set(changed).union(created).union(removed)).sorted()
        let shifted = changed.filter { id in
            guard let prior = beforeByID[id], let next = afterByID[id] else {
                return false
            }
            return prior.timelineStartFrame != next.timelineStartFrame
                || prior.timelineEndFrame != next.timelineEndFrame
        }
        let noOp = affected.isEmpty
        let resultRevision: Int
        if noOp {
            resultRevision = sourceIdentity.revision
        } else {
            let (next, overflow) = sourceIdentity.revision.addingReportingOverflow(1)
            guard !overflow else { return nil }
            resultRevision = next
        }
        let resultIdentity = TaptionEditingDocumentIdentity(
            generationID: sourceIdentity.generationID,
            revision: resultRevision
        )
        let changes = affected.map { id in
            TaptionEditingClipChange(
                clipID: id,
                before: beforeByID[id].map(TaptionEditingClipFrameRange.init),
                after: afterByID[id].map(TaptionEditingClipFrameRange.init)
            )
        }
        return TaptionEditingChangeReceipt(
            batchID: batchID,
            sourceIdentity: sourceIdentity,
            resultIdentity: resultIdentity,
            affectedClipIDs: affected,
            createdClipIDs: created,
            removedClipIDs: removed,
            shiftedClipIDs: shifted,
            changes: changes,
            isNoOp: noOp
        )
    }
}
