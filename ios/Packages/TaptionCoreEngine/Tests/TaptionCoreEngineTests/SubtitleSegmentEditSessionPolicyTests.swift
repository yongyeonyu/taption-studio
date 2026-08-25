import Foundation
import Testing
@testable import TaptionCoreEngine

struct SubtitleSegmentEditSessionPolicyTests {
    @Test func overwriteSessionPublishesDeltaThenOneConfirmationPlan() throws {
        let anchor = UUID()
        let next = UUID()
        let anchorRange = PackagedSubtitleSegmentFrameRange(
            startFrame: 0,
            endFrame: 30
        )
        let nextRange = PackagedSubtitleSegmentFrameRange(
            startFrame: 30,
            endFrame: 60
        )
        let index = PackagedSubtitleOverwriteSweepIndex(
            rows: [
                .init(id: anchor, sourceIndex: 0, frameRange: anchorRange, isSilence: false),
                .init(id: next, sourceIndex: 1, frameRange: nextRange, isSilence: false)
            ],
            anchorID: anchor
        )
        var controller = PackagedSubtitleSegmentUXController()
        controller.begin(PackagedSubtitleSegmentUXSession(
            segmentID: anchor,
            phase: .overwriteSweep,
            sourceRange: anchorRange,
            sourceFrameRanges: [anchor: anchorRange, next: nextRange],
            overwriteIndex: index
        ))

        let target = PackagedSubtitleSegmentFrameRange(startFrame: 30, endFrame: 60)
        let live = controller.updateOverwriteSweep(targetRange: target)
        #expect(live.crossedSegmentIDs == [next])
        #expect(controller.latestDelta?.frameRanges == [anchor: target])
        #expect(controller.latestDelta?.addedDimmedSegmentIDs == [next])

        let resolvedPlan = controller.endOverwriteSweep(targetRange: target)
        let plan = try #require(resolvedPlan)
        guard case let .requestOverwriteConfirmation(proposal, seams, revision) = plan else {
            Issue.record("expected overwrite confirmation")
            return
        }
        #expect(proposal.coveredSegmentIDs == [next])
        #expect(seams == [30])
        #expect(revision == index.sourceRevision)
        #expect(controller.session == nil)
    }

    @Test func unchangedAndCancelHaveExplicitTerminalState() throws {
        let id = UUID()
        let range = PackagedSubtitleSegmentFrameRange(startFrame: 10, endFrame: 20)
        let index = PackagedSubtitleOverwriteSweepIndex(
            rows: [.init(id: id, sourceIndex: 0, frameRange: range, isSilence: false)],
            anchorID: id
        )
        var controller = PackagedSubtitleSegmentUXController()
        let session = PackagedSubtitleSegmentUXSession(
            segmentID: id,
            phase: .overwriteSweep,
            sourceRange: range,
            sourceFrameRanges: [id: range],
            overwriteIndex: index
        )
        controller.begin(session)
        let resolvedPlan = controller.endOverwriteSweep(targetRange: range)
        let plan = try #require(resolvedPlan)
        #expect(plan == .unchanged(segmentID: id, sourceRevision: index.sourceRevision))

        controller.begin(session)
        controller.cancel()
        #expect(controller.session == nil)
        #expect(controller.latestDelta == nil)
    }
}
