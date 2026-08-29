import Foundation
import Testing
@testable import TaptionCoreEngine

struct NLEClipEditSessionPolicyTests {
    @Test func selectionAndMoveStayTransientUntilConfirm() throws {
        var session = try begin()
        let sourceClips = session.orderedClipIDs

        #expect(try move("c", to: 0, in: &session))
        #expect(session.orderedClipIDs == ["c", "a", "b"])
        #expect(session.hasChanges)

        let plan = try #require(try? NLEClipEditSessionPolicy.confirm(session).get())
        #expect(plan.clips.filter(\.isVideo).map(\.id) == ["c", "a", "b"])
        #expect(sourceClips == ["a", "b", "c"])
    }

    @Test func middleDeleteSlicesBoundarySubtitleAndRipplesRightSurvivor() throws {
        var session = try begin(subtitles: [
            .init(id: subtitleID, startFrame: 5, endFrame: 25)
        ])
        session = try NLEClipEditSessionPolicy.select(
            clipID: "b",
            expectedRevision: session.revision,
            in: session
        ).get()
        session = try NLEClipEditSessionPolicy.stageDelete(
            selectedClipID: "b",
            expectedRevision: session.revision,
            in: session
        ).get()
        let plan = try NLEClipEditSessionPolicy.confirm(session).get()

        #expect(plan.clips.filter(\.isVideo).map(\.id) == ["a", "c"])
        #expect(plan.selectedClipID == "c")
        #expect(plan.focusFrame == 10)
        #expect(plan.subtitles.map { $0.startFrame..<$0.endFrame } == [5..<10, 10..<15])
        #expect(plan.subtitles.first?.id == subtitleID)
        #expect(plan.subtitles.last?.id != subtitleID)
        #expect(plan.subtitles.allSatisfy { $0.sourceSubtitleID == subtitleID })
    }

    @Test func exactEdgesDoNotCreateZeroLengthSlices() throws {
        var session = try begin(subtitles: [
            .init(id: subtitleID, startFrame: 0, endFrame: 10),
            .init(id: UUID(), startFrame: 20, endFrame: 30)
        ])
        session = try NLEClipEditSessionPolicy.stageDelete(
            selectedClipID: "b",
            expectedRevision: session.revision,
            in: session
        ).get()
        let plan = try NLEClipEditSessionPolicy.confirm(session).get()

        #expect(plan.subtitles.map { $0.startFrame..<$0.endFrame } == [0..<10, 10..<20])
        #expect(plan.subtitles.allSatisfy { $0.frameCount > 0 })
    }

    @Test func generatedSliceIdentitySurvivesLaterReorderAndRepeatedConfirm() throws {
        var session = try begin(subtitles: [
            .init(id: subtitleID, startFrame: 5, endFrame: 25)
        ])
        session = try NLEClipEditSessionPolicy.stageDelete(
            selectedClipID: "b",
            expectedRevision: session.revision,
            in: session
        ).get()
        let sliced = try NLEClipEditSessionPolicy.confirm(session).get()
        let slicedIDs = Set(sliced.subtitles.map(\.id))

        #expect(try move("c", to: 0, in: &session))
        let reordered = try NLEClipEditSessionPolicy.confirm(session).get()
        let repeated = try NLEClipEditSessionPolicy.confirm(session).get()

        #expect(Set(reordered.subtitles.map(\.id)) == slicedIDs)
        #expect(repeated.subtitles.map(\.id) == reordered.subtitles.map(\.id))
    }

    @Test func boundarySubtitleIdentityIsStableBeforeDeleteAndAcrossReorder() throws {
        var session = try begin(subtitles: [
            .init(id: subtitleID, startFrame: 5, endFrame: 25)
        ])
        let initial = try NLEClipEditSessionPolicy.confirm(session).get()
        let repeated = try NLEClipEditSessionPolicy.confirm(session).get()

        #expect(initial.subtitles.map(\.id) == repeated.subtitles.map(\.id))
        #expect(Set(initial.subtitles.map(\.id)).count == 3)
        #expect(initial.subtitles.allSatisfy { $0.sourceSubtitleID == subtitleID })

        #expect(try move("c", to: 0, in: &session))
        let reordered = try NLEClipEditSessionPolicy.confirm(session).get()
        #expect(Set(reordered.subtitles.map(\.id)) == Set(initial.subtitles.map(\.id)))
    }

    @Test func deletionRemovesDisconnectedTransitionsAndResetRestoresEverything() throws {
        var session = try begin()
        session = try NLEClipEditSessionPolicy.stageDelete(
            selectedClipID: "b",
            expectedRevision: session.revision,
            in: session
        ).get()
        let deletedPlan = try NLEClipEditSessionPolicy.confirm(session).get()
        #expect(deletedPlan.transitions.isEmpty)
        #expect(deletedPlan.transitionDetails.isEmpty)
        #expect(deletedPlan.removedTransitions.count == 2)

        let reset = NLEClipEditSessionPolicy.reset(session)
        let resetPlan = try NLEClipEditSessionPolicy.confirm(reset).get()
        #expect(!resetPlan.hasChanges)
        #expect(resetPlan.clips.filter(\.isVideo).map(\.id) == ["a", "b", "c"])
        #expect(resetPlan.transitions.count == 2)
        #expect(resetPlan.transitionDetails.count == 2)
    }

    @Test func asymmetricDetailsSurviveReorderAndConfirm() throws {
        var session = try begin()
        #expect(try move("c", to: 0, in: &session))
        let reordered = try NLEClipEditSessionPolicy.confirm(session).get()

        #expect(reordered.transitions.count == reordered.transitionDetails.count)
        #expect(
            Set(reordered.transitionDetails.map(\.pair))
                == Set(reordered.transitions.map(\.pair))
        )
        #expect(
            reordered.transitionDetails.allSatisfy {
                $0.framesBeforeEditPoint == 0
                    && $0.framesAfterEditPoint == 2
            }
        )
    }

    @Test func lastRemainingClipCannotBeDeleted() throws {
        var session = try begin()
        session = try NLEClipEditSessionPolicy.stageDelete(
            selectedClipID: "a",
            expectedRevision: session.revision,
            in: session
        ).get()
        session = try NLEClipEditSessionPolicy.stageDelete(
            selectedClipID: "b",
            expectedRevision: session.revision,
            in: session
        ).get()

        #expect(session.clipCount == 1)
        #expect(!session.canDeleteSelection)
        #expect(
            NLEClipEditSessionPolicy.stageDelete(
                selectedClipID: "c",
                expectedRevision: session.revision,
                in: session
            ) == .failure(.cannotDeleteLastClip)
        )
    }

    private let subtitleID = UUID(uuidString: "00000000-0000-0000-0000-000000000111")!

    private func begin(
        subtitles: [NLEClipEditSubtitleSlice] = []
    ) throws -> NLEClipEditSessionSnapshot {
        let transitions = [transition("a", "b"), transition("b", "c")]
        return try NLEClipEditSessionPolicy.begin(
            clips: [clip("a", 0), clip("b", 10), clip("c", 20)],
            subtitles: subtitles,
            transitions: transitions,
            transitionDetails: transitions.map {
                NLEClipTransitionDetails(
                    pair: $0.pair,
                    kind: $0.kind,
                    framesBeforeEditPoint: 0,
                    framesAfterEditPoint: 2
                )
            },
            selectedClipID: "a",
            timelineFPS: 30
        ).get()
    }

    private func move(
        _ clipID: String,
        to index: Int,
        in session: inout NLEClipEditSessionSnapshot
    ) throws -> Bool {
        try NLEClipEditSessionPolicy.move(
            clipID: clipID,
            to: index,
            expectedRevision: session.revision,
            in: &session
        ).get()
    }

    private func clip(_ id: String, _ start: Int) -> NLETimelineClip {
        NLETimelineClip(
            id: id,
            trackID: "video",
            trackType: "video",
            trackOrder: 0,
            order: start / 10,
            timelineStartFrame: start,
            timelineEndFrame: start + 10,
            sourceStartFrame: 0,
            sourceEndFrame: 10,
            sourceMediaFrameCount: 10,
            sourceFPS: 30,
            sourceInstanceID: id,
            isVideo: true
        )
    }

    private func transition(_ left: String, _ right: String) -> NLEClipTransition {
        NLEClipTransition(
            leftClipID: left,
            rightClipID: right,
            durationFrames: 2
        )
    }
}
