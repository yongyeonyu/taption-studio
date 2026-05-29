import Testing
@testable import iPadSubtitleEditor

struct VoiceInputBoundaryDraftStateTests {
    @Test func currentPositionStartsFromCurrentFrame() {
        let draft = VoiceInputBoundaryDraftState(
            currentFrame: 120,
            totalFrames: 300,
            fps: 30
        )

        #expect(draft.hasMarkedStart == false)
        #expect(draft.currentPositionText == "00:04 | F 120")
        #expect(draft.startPositionText == nil)
        #expect(draft.candidateRange == nil)
    }

    @Test func markedStartBuildsSortedCandidateRangeAfterMinimumSpan() {
        let initial = VoiceInputBoundaryDraftState(
            currentFrame: 90,
            totalFrames: 300,
            fps: 30
        )
        let draft = initial.markingStart(at: 30)

        #expect(draft.hasMarkedStart)
        #expect(draft.startPositionText == "00:01 | F 30")
        #expect(draft.candidateRange == 30...90)
        #expect(draft.durationText == "2.00s | 60 frames")
    }

    @Test func candidateRangeStaysNilUntilMinimumSpanIsReached() {
        let draft = VoiceInputBoundaryDraftState(
            currentFrame: 32,
            totalFrames: 300,
            fps: 30,
            startFrame: 30
        )

        #expect(draft.minimumFrameSpan == 3)
        #expect(draft.candidateRange == nil)
        #expect(draft.durationText == "0.00s | 0 frames")
    }
}
