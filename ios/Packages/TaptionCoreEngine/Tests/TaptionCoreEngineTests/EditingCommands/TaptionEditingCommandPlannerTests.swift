import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite("Clean-room edit command planner")
struct TaptionEditingCommandPlannerTests {
    private let identity = TaptionEditingDocumentIdentity(
        generationID: "generation-a",
        revision: 7
    )

    @Test func localTransportRoundTripsWithoutChangingTypedCommands() throws {
        let batch = TaptionEditingCommandBatch(
            batchID: "transport-1",
            expectedIdentity: identity,
            commands: [
                .trim(clipID: "a", edge: .trailing, direction: .shorten, frameDelta: 3, minimumFrameCount: 1),
                .addCut(clipID: "a", timelineFrame: 12, minimumSideFrames: 1),
                .move(clipID: "a", direction: .next),
                .moveToIndex(clipID: "a", sameTrackIndex: 2),
                .delete(clipID: "b")
            ]
        )
        let encoded = try JSONEncoder().encode(TaptionEditingCommandEnvelope(batch: batch))
        let decoded = try JSONDecoder().decode(TaptionEditingCommandEnvelope.self, from: encoded)
        #expect(try decoded.batch() == batch)
    }

    @Test func visualVerificationFramesRejectStaleIdentityAndCoverChangedEdges() throws {
        let proposal = try proposal(from: TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "visual-1",
                expectedIdentity: identity,
                commands: [.addCut(clipID: "a", timelineFrame: 15, minimumSideFrames: 1)]
            ),
            against: makeSnapshot(clips: [clip("a", 0, 30, order: 0)])
        ))
        #expect(TaptionEditingVisualVerificationPlan.frames(for: proposal, currentIdentity: identity) == [0, 14, 15, 29])
        #expect(try TaptionEditingVisualVerificationPlan.capture(
            proposal: proposal,
            currentIdentity: { identity },
            renderer: { "frame-\($0)" }
        ) == ["frame-0", "frame-14", "frame-15", "frame-29"])
        #expect(TaptionEditingVisualVerificationPlan.frames(
            for: proposal,
            currentIdentity: .init(generationID: "stale", revision: 7)
        ) == nil)
    }

    @Test func dryRunIsDeterministicAndLeavesSourceUntouched() throws {
        let source = [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        let snapshot = makeSnapshot(clips: source)
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-1",
            expectedIdentity: identity,
            commands: [.move(clipID: "a", direction: .next)]
        )

        let first = TaptionEditingCommandPlanner.plan(batch, against: snapshot)
        let second = TaptionEditingCommandPlanner.plan(batch, against: snapshot)
        #expect(first == second)
        #expect(snapshot.clips == source)

        let proposal = try proposal(from: first)
        #expect(proposal.proposedClips.map(\.id) == ["b", "a"])
        #expect(proposal.receipt.sourceIdentity == identity)
        #expect(proposal.receipt.resultIdentity.revision == 8)
        #expect(proposal.receipt.affectedClipIDs == ["a", "b"])
        #expect(proposal.receipt.shiftedClipIDs == ["a", "b"])
        #expect(!proposal.receipt.isNoOp)
    }

    @Test func cutReceiptNamesCreatedAndChangedStableIDs() throws {
        let snapshot = makeSnapshot(clips: [clip("a", 0, 60, order: 0)])
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-cut",
            expectedIdentity: identity,
            commands: [
                .addCut(clipID: "a", timelineFrame: 30, minimumSideFrames: 1)
            ]
        )

        let planned = TaptionEditingCommandPlanner.plan(batch, against: snapshot)
        let receipt = try proposal(from: planned).receipt
        #expect(receipt.createdClipIDs == ["a_cut_30"])
        #expect(receipt.removedClipIDs.isEmpty)
        #expect(receipt.affectedClipIDs == ["a", "a_cut_30"])
        #expect(receipt.changes.first { $0.clipID == "a" }?.before?.timelineEndFrame == 60)
        #expect(receipt.changes.first { $0.clipID == "a" }?.after?.timelineEndFrame == 30)
        #expect(receipt.changes.first { $0.clipID == "a_cut_30" }?.before == nil)
        #expect(receipt.changes.first { $0.clipID == "a_cut_30" }?.after?.timelineStartFrame == 30)
    }

    @Test func emptyBatchProducesARevisionStableNoOp() throws {
        let snapshot = makeSnapshot(clips: [clip("a", 0, 30, order: 0)])
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-empty",
            expectedIdentity: identity,
            commands: []
        )

        let proposal = try proposal(
            from: TaptionEditingCommandPlanner.plan(batch, against: snapshot)
        )
        #expect(proposal.proposedClips == snapshot.clips)
        #expect(proposal.receipt.isNoOp)
        #expect(proposal.receipt.resultIdentity == identity)
        #expect(proposal.receipt.changes.isEmpty)
    }

    @Test func staleGenerationOrRevisionRejectsWithoutAProposal() {
        let snapshot = makeSnapshot(clips: [clip("a", 0, 30, order: 0)])
        for stale in [
            TaptionEditingDocumentIdentity(generationID: "generation-b", revision: 7),
            TaptionEditingDocumentIdentity(generationID: "generation-a", revision: 6)
        ] {
            let result = TaptionEditingCommandPlanner.plan(
                TaptionEditingCommandBatch(
                    batchID: "batch-stale",
                    expectedIdentity: stale,
                    commands: [.delete(clipID: "a")]
                ),
                against: snapshot
            )
            #expect(result == .rejected(.staleDocument))
        }
    }

    @Test func lockedTargetRejectsTheWholeBatch() {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)],
            lockedClipIDs: ["b"]
        )
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-locked",
            expectedIdentity: identity,
            commands: [
                .trim(
                    clipID: "a",
                    edge: .trailing,
                    direction: .shorten,
                    frameDelta: 2,
                    minimumFrameCount: 1
                ),
                .delete(clipID: "b")
            ]
        )

        #expect(
            TaptionEditingCommandPlanner.plan(batch, against: snapshot)
                == .rejected(.lockedClip(clipID: "b"))
        )
        #expect(snapshot.clips.map(\.timelineEndFrame) == [30, 60])
    }

    @Test func indirectChangeToLockedClipRejectsTheWholeBatch() {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)],
            lockedClipIDs: ["b"]
        )
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-locked-neighbor",
            expectedIdentity: identity,
            commands: [.move(clipID: "a", direction: .next)]
        )

        #expect(
            TaptionEditingCommandPlanner.plan(batch, against: snapshot)
                == .rejected(.lockedClip(clipID: "b"))
        )
        #expect(snapshot.clips.map(\.id) == ["a", "b"])
    }

    @Test func operationAndRepeatedTargetBudgetsFailClosed() {
        let snapshot = makeSnapshot(clips: [clip("a", 0, 30, order: 0)])
        let repeated: [NLESingleVideoTrackCommand] = [
            .trim(
                clipID: "a",
                edge: .trailing,
                direction: .shorten,
                frameDelta: 1,
                minimumFrameCount: 1
            ),
            .trim(
                clipID: "a",
                edge: .trailing,
                direction: .shorten,
                frameDelta: 1,
                minimumFrameCount: 1
            )
        ]
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-budget",
            expectedIdentity: identity,
            commands: repeated
        )

        #expect(
            TaptionEditingCommandPlanner.plan(
                batch,
                against: snapshot,
                limits: TaptionEditingCommandLimits(
                    maximumOperationCount: 1,
                    maximumOperationsPerTarget: 2,
                    maximumClipCount: 10
                )
            ) == .rejected(.operationBudgetExceeded)
        )
        #expect(
            TaptionEditingCommandPlanner.plan(
                batch,
                against: snapshot,
                limits: TaptionEditingCommandLimits(
                    maximumOperationCount: 2,
                    maximumOperationsPerTarget: 1,
                    maximumClipCount: 10
                )
            ) == .rejected(.targetRepetitionBudgetExceeded(clipID: "a"))
        )
    }

    @Test func cutCannotGrowPastTheClipBudget() {
        let snapshot = makeSnapshot(clips: [clip("a", 0, 30, order: 0)])
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-clip-budget",
            expectedIdentity: identity,
            commands: [
                .addCut(clipID: "a", timelineFrame: 15, minimumSideFrames: 1)
            ]
        )

        #expect(
            TaptionEditingCommandPlanner.plan(
                batch,
                against: snapshot,
                limits: TaptionEditingCommandLimits(
                    maximumOperationCount: 1,
                    maximumOperationsPerTarget: 1,
                    maximumClipCount: 1
                )
            ) == .rejected(.clipBudgetExceeded)
        )
    }

    @Test func engineFailureDoesNotReturnAPartialFirstEdit() {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        )
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-atomic",
            expectedIdentity: identity,
            commands: [
                .delete(clipID: "a"),
                .delete(clipID: "missing")
            ]
        )

        #expect(
            TaptionEditingCommandPlanner.plan(batch, against: snapshot)
                == .rejected(.engine(.targetIsNotVideoClip))
        )
        #expect(snapshot.clips.map(\.id) == ["a", "b"])
    }

    @Test func cancellationBeforeOrDuringBatchRejectsWithoutAProposal() {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        )
        let batch = TaptionEditingCommandBatch(
            batchID: "batch-cancel",
            expectedIdentity: identity,
            commands: [.move(clipID: "a", direction: .next)]
        )
        let counter = CancellationCounter()
        let result = TaptionEditingCommandPlanner.plan(
            batch,
            against: snapshot,
            isCancelled: {
                counter.checks += 1
                return counter.checks == 2
            }
        )

        #expect(result == .rejected(.cancelled))
        #expect(snapshot.clips.map(\.id) == ["a", "b"])
    }

    @Test func cancellationAfterTheFinalCommandRejectsWithoutAProposal() {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        )
        let counter = CancellationCounter()
        let result = TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "batch-final-cancel",
                expectedIdentity: identity,
                commands: [.move(clipID: "a", direction: .next)]
            ),
            against: snapshot,
            isCancelled: {
                counter.checks += 1
                return counter.checks == 3
            }
        )

        #expect(result == .rejected(.cancelled))
        #expect(snapshot.clips.map(\.id) == ["a", "b"])
    }

    @Test func acceptRequiresTheExactPreviewedSnapshot() throws {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        )
        let proposal = try proposal(from: TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "batch-accept",
                expectedIdentity: identity,
                commands: [.move(clipID: "a", direction: .next)]
            ),
            against: snapshot
        ))

        let accepted = TaptionEditingCommandPlanner.accept(proposal, against: snapshot)
        guard case let .accepted(result, receipt) = accepted else {
            Issue.record("Expected acceptance, got \(accepted)")
            return
        }
        #expect(result.clips == proposal.proposedClips)
        #expect(result.identity == receipt.resultIdentity)

        let stale = TaptionEditingSnapshot(
            identity: snapshot.identity,
            clips: [clip("a", 0, 29, order: 0), clip("b", 29, 59, order: 1)],
            timelineFPS: 30
        )
        #expect(
            TaptionEditingCommandPlanner.accept(proposal, against: stale)
                == .rejected(.staleDocument)
        )
    }

    @Test func acceptRejectsInconsistentProposalAndReceipt() throws {
        let snapshot = makeSnapshot(
            clips: [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        )
        let proposal = try proposal(from: TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "batch-consistent",
                expectedIdentity: identity,
                commands: [.move(clipID: "a", direction: .next)]
            ),
            against: snapshot
        ))

        let wrongBatch = TaptionEditingProposal(
            batchID: "batch-other",
            sourceIdentity: proposal.sourceIdentity,
            sourceClips: proposal.sourceClips,
            sourceTimelineFPS: proposal.sourceTimelineFPS,
            sourceLockedClipIDs: proposal.sourceLockedClipIDs,
            proposedClips: proposal.proposedClips,
            receipt: proposal.receipt
        )
        #expect(
            TaptionEditingCommandPlanner.accept(wrongBatch, against: snapshot)
                == .rejected(.invalidBatchIdentity)
        )

        let wrongResult = TaptionEditingProposal(
            batchID: proposal.batchID,
            sourceIdentity: proposal.sourceIdentity,
            sourceClips: proposal.sourceClips,
            sourceTimelineFPS: proposal.sourceTimelineFPS,
            sourceLockedClipIDs: proposal.sourceLockedClipIDs,
            proposedClips: proposal.sourceClips,
            receipt: proposal.receipt
        )
        #expect(
            TaptionEditingCommandPlanner.accept(wrongResult, against: snapshot)
                == .rejected(.invalidSnapshot)
        )
    }

    @Test func acceptRejectsSelfConsistentProposalThatChangesALockedClip() throws {
        let clips = [clip("a", 0, 30, order: 0), clip("b", 30, 60, order: 1)]
        let unlocked = makeSnapshot(clips: clips)
        let locked = makeSnapshot(clips: clips, lockedClipIDs: ["a"])
        let proposal = try proposal(from: TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "batch-forged-locked",
                expectedIdentity: identity,
                commands: [.move(clipID: "a", direction: .next)]
            ),
            against: unlocked
        ))
        let forged = TaptionEditingProposal(
            batchID: proposal.batchID,
            sourceIdentity: proposal.sourceIdentity,
            sourceClips: proposal.sourceClips,
            sourceTimelineFPS: proposal.sourceTimelineFPS,
            sourceLockedClipIDs: ["a"],
            proposedClips: proposal.proposedClips,
            receipt: proposal.receipt
        )

        #expect(
            TaptionEditingCommandPlanner.accept(forged, against: locked)
                == .rejected(.lockedClip(clipID: "a"))
        )
    }

    @Test func deletingTheFinalClipAllowsARevisionStableEmptyFollowUp() throws {
        let snapshot = makeSnapshot(clips: [clip("a", 0, 30, order: 0)])
        let deletion = try proposal(from: TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "batch-delete-final",
                expectedIdentity: identity,
                commands: [.delete(clipID: "a")]
            ),
            against: snapshot
        ))
        guard case let .accepted(emptySnapshot, receipt) =
            TaptionEditingCommandPlanner.accept(deletion, against: snapshot) else {
            Issue.record("Expected final delete acceptance")
            return
        }
        #expect(emptySnapshot.clips.isEmpty)
        #expect(receipt.removedClipIDs == ["a"])

        let followUp = try proposal(from: TaptionEditingCommandPlanner.plan(
            TaptionEditingCommandBatch(
                batchID: "batch-empty-follow-up",
                expectedIdentity: emptySnapshot.identity,
                commands: []
            ),
            against: emptySnapshot
        ))
        #expect(followUp.proposedClips.isEmpty)
        #expect(followUp.receipt.isNoOp)
        #expect(followUp.receipt.resultIdentity == emptySnapshot.identity)
    }

    @Test func invalidSnapshotAndRevisionOverflowFailClosed() throws {
        let duplicate = makeSnapshot(clips: [
            clip("a", 0, 30, order: 0),
            clip("a", 30, 60, order: 1)
        ])
        let empty = TaptionEditingCommandBatch(
            batchID: "batch-invalid",
            expectedIdentity: identity,
            commands: []
        )
        #expect(
            TaptionEditingCommandPlanner.plan(empty, against: duplicate)
                == .rejected(.invalidSnapshot)
        )

        let maximumIdentity = TaptionEditingDocumentIdentity(
            generationID: "generation-a",
            revision: Int.max
        )
        let maximumSnapshot = TaptionEditingSnapshot(
            identity: maximumIdentity,
            clips: [clip("a", 0, 30, order: 0)],
            timelineFPS: 30
        )
        let changing = TaptionEditingCommandBatch(
            batchID: "batch-overflow",
            expectedIdentity: maximumIdentity,
            commands: [.delete(clipID: "a")]
        )
        #expect(
            TaptionEditingCommandPlanner.plan(changing, against: maximumSnapshot)
                == .rejected(.revisionOverflow)
        )
    }

    private func makeSnapshot(
        clips: [NLETimelineClip],
        lockedClipIDs: Set<String> = []
    ) -> TaptionEditingSnapshot {
        TaptionEditingSnapshot(
            identity: identity,
            clips: clips,
            timelineFPS: 30,
            lockedClipIDs: lockedClipIDs
        )
    }

    private func proposal(
        from plan: TaptionEditingCommandPlan
    ) throws -> TaptionEditingProposal {
        guard case .proposal(let proposal) = plan else {
            Issue.record("Expected proposal, got \(plan)")
            throw TestFailure()
        }
        return proposal
    }

    private func clip(
        _ id: String,
        _ start: Int,
        _ end: Int,
        order: Int
    ) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: order,
            timelineStartFrame: start,
            timelineEndFrame: end,
            sourceStartFrame: start,
            sourceEndFrame: end,
            sourceMediaFrameCount: 1_000,
            sourceFPS: 30,
            sourceInstanceID: "source",
            isVideo: true
        )
    }

    private struct TestFailure: Error {}

    private final class CancellationCounter: @unchecked Sendable {
        var checks = 0
    }
}
