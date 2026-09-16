import Foundation
import TaptionSubtitleLearningKit
import Testing
@testable import Taption

@MainActor
struct ContentViewModelSubtitleLearningProposalTests {
    @Test
    func boundaryAndTextProposalCommitAsOneUndoableEdit() throws {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let first = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        let second = SubtitleSegment(index: 2, start: 2, end: 3, text: "다음")
        model.subtitles = [first, second]
        let revision = model.subtitleSourceRevision
        let fps = model.videoState.normalizedFPS
        let snapshot = SubtitleLearningReviewedProposalBatch.snapshot(
            captions: model.subtitles,
            generation: 1,
            sourceRevision: revision,
            sourceFPS: fps
        )
        let boundaryFrame = (snapshot.cues[0].endFrame + snapshot.cues[1].startFrame) / 2
        let boundary = SubtitleLearningProposal(
            generation: 1,
            sourceRevision: revision,
            language: "kor",
            kind: .boundaryTiming,
            sourceCues: snapshot.cues,
            cues: [
                SubtitleLearningCueChange(cueID: first.id, endFrame: boundaryFrame),
                SubtitleLearningCueChange(cueID: second.id, startFrame: boundaryFrame)
            ],
            artifactID: UUID()
        )
        let text = SubtitleLearningProposal(
            generation: 1,
            sourceRevision: revision,
            language: "kor",
            kind: .llmAdapter,
            sourceCues: snapshot.cues,
            cues: [SubtitleLearningCueChange(cueID: first.id, text: "교정문")],
            artifactID: UUID()
        )
        let batch = SubtitleLearningReviewedProposalBatch(
            generation: 1,
            sourceRevision: revision,
            sourceFPS: fps,
            proposals: [boundary, text]
        )

        #expect(model.applySubtitleLearningProposalBatch(batch))
        #expect(model.subtitleSourceRevision == revision + 1)
        #expect(model.subtitles[0].text == "교정문")
        #expect(
            FrameClockSync.frame(for: model.subtitles[0].end, fps: fps, mode: .nearest)
                == boundaryFrame
        )
        #expect(
            FrameClockSync.frame(for: model.subtitles[1].start, fps: fps, mode: .nearest)
                == boundaryFrame
        )

        #expect(model.undoSubtitleEdit())
        #expect(model.subtitles == [first, second])
        #expect(model.redoSubtitleEdit())
        #expect(model.subtitles[0].text == "교정문")
    }

    @Test
    func staleProposalCannotMutateCanonicalCaptions() {
        let model = ContentViewModel(previewMode: false, automationLogger: { _, _ in })
        let segment = SubtitleSegment(index: 1, start: 0, end: 1, text: "원문")
        model.subtitles = [segment]
        let revision = model.subtitleSourceRevision
        let fps = model.videoState.normalizedFPS
        let snapshot = SubtitleLearningReviewedProposalBatch.snapshot(
            captions: model.subtitles,
            generation: 1,
            sourceRevision: revision,
            sourceFPS: fps
        )
        let proposal = SubtitleLearningProposal(
            generation: 1,
            sourceRevision: revision,
            language: "kor",
            kind: .llmAdapter,
            sourceCues: snapshot.cues,
            cues: [SubtitleLearningCueChange(cueID: segment.id, text: "늦은 결과")]
        )
        let batch = SubtitleLearningReviewedProposalBatch(
            generation: 1,
            sourceRevision: revision,
            sourceFPS: fps,
            proposals: [proposal]
        )
        model.subtitles = [segment.updatingText("현재 문서")]

        #expect(!model.applySubtitleLearningProposalBatch(batch))
        #expect(model.subtitles.map(\.text) == ["현재 문서"])
    }

    @Test
    func llmOutputMustPreserveEveryStableCueIDAndOrder() throws {
        let first = SubtitleLearningCueSnapshot(
            cueID: UUID(),
            text: "teh",
            startFrame: 0,
            endFrame: 30
        )
        let second = SubtitleLearningCueSnapshot(
            cueID: UUID(),
            text: "next",
            startFrame: 30,
            endFrame: 60
        )
        let valid = """
        {"cues":[{"cueID":"\(first.cueID)","text":"the"},{"cueID":"\(second.cueID)","text":"next"}]}
        """
        let changes = try SubtitleLearningArtifactProposalRuntime.llmChanges(
            from: valid,
            sourceCues: [first, second]
        )
        #expect(changes == [SubtitleLearningCueChange(cueID: first.cueID, text: "the")])

        let reordered = """
        {"cues":[{"cueID":"\(second.cueID)","text":"next"},{"cueID":"\(first.cueID)","text":"the"}]}
        """
        #expect(throws: SubtitleLearningArtifactProposalRuntimeError.invalidModelOutput) {
            _ = try SubtitleLearningArtifactProposalRuntime.llmChanges(
                from: reordered,
                sourceCues: [first, second]
            )
        }
    }
}

/// The app target compiles with `default-isolation = MainActor`, so
/// `SubtitleLearningProposalRuntimeProtocol` is main-actor isolated and an
/// `actor` cannot adopt it. A `@MainActor final class` is the matching shape
/// for a test double: everything it does is synchronous bookkeeping.
@MainActor
private final class ImmediateSubtitleLearningProposalRuntime:
    SubtitleLearningProposalRuntimeProtocol {
    let result: SubtitleLearningProposalRuntimeResult

    init(result: SubtitleLearningProposalRuntimeResult) {
        self.result = result
    }

    func makeProposals(
        captions _: [SubtitleSegment],
        sourceRevision _: Int,
        sourceFPS _: Double,
        languageTag _: String?,
        generation _: UInt64,
        onProgress: (@Sendable (Double) -> Void)?
    ) async throws -> SubtitleLearningProposalRuntimeResult {
        onProgress?(1)
        return result
    }
}

@MainActor
struct SubtitleLearningProposalCoordinatorTests {
    @Test
    func noArtifactResultPublishesNoArtifactsWithoutAProposal() async {
        let runtime = ImmediateSubtitleLearningProposalRuntime(
            result: SubtitleLearningProposalRuntimeResult(
                proposals: [],
                activeArtifactCount: 0
            )
        )
        let coordinator = SubtitleLearningProposalCoordinator(runtime: runtime)
        coordinator.start(
            captions: [SubtitleSegment(index: 1, start: 0, end: 1, text: "caption")],
            sourceRevision: 1,
            sourceFPS: 30,
            languageTag: "en-US"
        )
        for _ in 0..<20 where coordinator.phase == .running {
            await Task.yield()
        }
        #expect(coordinator.phase == .noArtifacts)
        #expect(coordinator.batch == nil)
    }
}
