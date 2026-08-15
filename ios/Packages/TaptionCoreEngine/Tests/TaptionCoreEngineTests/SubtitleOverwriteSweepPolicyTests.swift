import Foundation
import Testing
@testable import TaptionCoreEngine

@Suite("Packaged subtitle overwrite and edit policies")
struct SubtitleOverwriteSweepPolicyTests {
    @Test func sweepExcludesSilenceAndReversesByDelta() throws {
        let anchor = row("11111111-1111-1111-1111-111111111111", 0, 0, 30)
        let first = row("22222222-2222-2222-2222-222222222222", 1, 30, 60)
        let silence = row(
            "33333333-3333-3333-3333-333333333333",
            2,
            60,
            90,
            isSilence: true
        )
        let second = row("44444444-4444-4444-4444-444444444444", 3, 90, 120)
        let third = row("55555555-5555-5555-5555-555555555555", 4, 120, 150)
        let index = PackagedSubtitleOverwriteSweepIndex(
            rows: [anchor, first, silence, second, third],
            anchorID: anchor.id
        )
        var state = PackagedSubtitleOverwriteSweepState()

        let forward = PackagedSubtitleOverwriteSweepPolicy.update(
            index: index,
            state: &state,
            targetRange: .init(startFrame: 105, endFrame: 135)
        )
        #expect(forward.crossedSegmentIDs == [first.id, second.id, third.id])
        #expect(forward.crossedBoundaryFrames == [30, 90, 120])
        #expect(!forward.crossedSegmentIDs.contains(silence.id))
        #expect(state.addedSegmentIDs == [first.id, second.id, third.id])

        let reversed = PackagedSubtitleOverwriteSweepPolicy.update(
            index: index,
            state: &state,
            targetRange: .init(startFrame: 30, endFrame: 60)
        )
        #expect(reversed.crossedSegmentIDs == [first.id])
        #expect(state.removedSegmentIDs == [second.id, third.id])

        let finished = PackagedSubtitleOverwriteSweepPolicy.finish(
            index: index,
            state: &state,
            targetRange: .init(startFrame: 30, endFrame: 60)
        )
        let proposal = try #require(finished.proposal)
        #expect(proposal.anchorID == anchor.id)
        #expect(proposal.coveredSegmentIDs == [first.id])
        #expect(proposal.selectedSegmentIDs == [anchor.id, first.id])
        #expect(proposal.direction == .next)
        #expect(state.proposalBuildCount == 1)
    }

    @Test func splitTrimMergeAndSeamOwnershipAreFrameOnly() throws {
        let source = PackagedSubtitleSegmentFrameRange(
            startFrame: 30,
            endFrame: 90
        )
        let split = try #require(
            PackagedSubtitleSegmentEditPolicy.split(
                range: source,
                at: 50,
                minimumSideFrames: 10
            )
        )
        #expect(split.leading == .init(startFrame: 30, endFrame: 50))
        #expect(split.trailing == .init(startFrame: 50, endFrame: 90))
        #expect(
            PackagedSubtitleSegmentEditPolicy.trim(
                range: source,
                edge: .start,
                targetFrame: 89,
                totalFrames: 120,
                minimumDurationFrames: 10
            ) == .init(startFrame: 80, endFrame: 90)
        )
        #expect(
            PackagedSubtitleSegmentEditPolicy.mergedRange([
                .init(startFrame: 60, endFrame: 90),
                .init(startFrame: 30, endFrame: 60)
            ]) == source
        )

        let firstID = UUID()
        let secondID = UUID()
        let owners = PackagedSubtitleSharedSeamOwnershipPolicy
            .resolveHandleOwners(
                orderedRealSegmentIDs: [firstID, secondID],
                attachedHandleKeys: [
                    .init(segmentID: firstID, edge: .end),
                    .init(segmentID: secondID, edge: .start)
                ],
                selectedSegmentID: secondID
            )
        #expect(owners.contains(.init(segmentID: secondID, edge: .start)))
        #expect(!owners.contains(.init(segmentID: firstID, edge: .end)))
    }

    @Test func revisionIgnoresSilenceButTracksRealFrameTruth() {
        let real = row("11111111-1111-1111-1111-111111111111", 0, 0, 30)
        let silence = row(
            "22222222-2222-2222-2222-222222222222",
            1,
            30,
            60,
            isSilence: true
        )
        let baseline = PackagedSubtitleSegmentSourceRevision.resolve(
            rows: [real, silence]
        )
        let movedSilence = row(
            "22222222-2222-2222-2222-222222222222",
            1,
            40,
            70,
            isSilence: true
        )
        #expect(
            PackagedSubtitleSegmentSourceRevision.resolve(
                rows: [real, movedSilence]
            ) == baseline
        )
        let movedReal = row(
            "11111111-1111-1111-1111-111111111111",
            0,
            1,
            31
        )
        #expect(
            PackagedSubtitleSegmentSourceRevision.resolve(
                rows: [movedReal, silence]
            ) != baseline
        )
    }

    private func row(
        _ uuid: String,
        _ sourceIndex: Int,
        _ startFrame: Int,
        _ endFrame: Int,
        isSilence: Bool = false
    ) -> PackagedSubtitleOverwriteSweepRow {
        PackagedSubtitleOverwriteSweepRow(
            id: UUID(uuidString: uuid)!,
            sourceIndex: sourceIndex,
            frameRange: .init(startFrame: startFrame, endFrame: endFrame),
            isSilence: isSilence
        )
    }
}
