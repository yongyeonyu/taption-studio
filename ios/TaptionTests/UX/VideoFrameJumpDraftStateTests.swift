import Testing
@testable import Taption

struct VideoFrameJumpDraftStateTests {
    @Test func startsFromCurrentFrameAndClampsToTimelineRange() {
        let draft = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)

        #expect(draft.frameText == "120")
        #expect(draft.originalFrame == 120)
        #expect(draft.committedFrame == 120)
        #expect(draft.timeText == "00:04")
        #expect(draft.frameRangeText == "0-300")
        #expect(draft.isPrimedForReplacement)
    }

    @Test func eachPresentationCarriesItsOwnTokenAndKeepsItWhileEdited() {
        var draft = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)
        let token = draft.presentationToken

        // Every edit path is the same presentation: a deferred action stamped
        // when the popup opened must still match after the user drags or types.
        draft.step(4)
        draft.enterDigit(9)
        draft.updateFrameText("77")
        draft.backspace()
        draft.clear()
        #expect(draft.presentationToken == token)

        // Reopening on the identical frame is a different presentation, even
        // though every value it exposes is identical.
        let reopened = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)
        #expect(reopened.originalFrame == 120)
        #expect(reopened.presentationToken != token)
    }

    @Test func textInputKeepsNumbersOnlyAndCommitClamps() {
        var draft = VideoFrameJumpDraftState(currentFrame: 0, totalFrames: 300, fps: 30)

        draft.updateFrameText("4a2")
        #expect(draft.frameText == "42")
        #expect(draft.committedFrame == 42)

        draft.updateFrameText("999")
        #expect(draft.committedFrame == 300)

        draft.updateFrameText("")
        #expect(draft.committedFrame == nil)
        #expect(draft.canCommit == false)
    }

    @Test func textInputCapsFrameDigits() {
        var draft = VideoFrameJumpDraftState(currentFrame: 0, totalFrames: 999_999, fps: 30)

        draft.updateFrameText("12345678901234567890")
        #expect(draft.frameText == "123456789012345")

        for _ in 0..<10 {
            draft.enterDigit(9)
        }
        #expect(draft.frameText == "123456789012345")
    }

    @Test func firstDigitReplacesSelectedCurrentFrameAndLaterDigitsAppend() {
        var draft = VideoFrameJumpDraftState(currentFrame: 123, totalFrames: 300, fps: 30)

        draft.enterDigit(4)
        #expect(draft.frameText == "4")
        #expect(draft.committedFrame == 4)
        #expect(!draft.isPrimedForReplacement)

        draft.enterDigit(2)
        #expect(draft.frameText == "42")
        #expect(draft.committedFrame == 42)
    }

    @Test func backspaceAndClearDropDigitsWithoutShowingKeyboard() {
        var draft = VideoFrameJumpDraftState(currentFrame: 120, totalFrames: 300, fps: 30)

        draft.backspace()
        #expect(draft.frameText == "")
        #expect(draft.committedFrame == nil)

        draft.enterDigit(8)
        draft.enterDigit(5)
        draft.clear()
        #expect(draft.frameText == "")
        #expect(draft.committedFrame == nil)
    }

    @Test func stepButtonsMoveOneFrameAndRespectBounds() {
        var draft = VideoFrameJumpDraftState(currentFrame: 1, totalFrames: 3, fps: 30)

        draft.step(-1)
        #expect(draft.committedFrame == 0)

        draft.step(-1)
        #expect(draft.committedFrame == 0)

        draft.step(1)
        draft.step(1)
        draft.step(1)
        draft.step(1)
        #expect(draft.committedFrame == 3)
        #expect(!draft.isPrimedForReplacement)
    }
}
