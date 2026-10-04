import Testing
@testable import Taption

struct WordCorrectionAppleReviewRuntimeTests {
    @Test func priorityWorkAndInvalidInputsDeclineReview() async {
        let owner = UUID()
        WordCorrectionAppleReviewRuntime.notePriorityWork(true, owner: owner, kind: "test_recognition")
        #expect(!(await WordCorrectionAppleReviewRuntime.approve(from: "teh", to: "the", context: "a teh word", language: "eng")))
        WordCorrectionAppleReviewRuntime.clearPriorityWork(owner: owner)
        #expect(!(await WordCorrectionAppleReviewRuntime.approve(from: "two words", to: "word", context: "", language: "eng")))
        #expect(!(await WordCorrectionAppleReviewRuntime.approve(from: "teh", to: "the", context: "", language: nil)))
    }
    @Test func acceptsOnlyTheExactCorrectionToken() {
        #expect(WordCorrectionAppleReviewRuntime.responseApproves("ERROR_CORRECTION"))
        #expect(!WordCorrectionAppleReviewRuntime.responseApproves("REJECT"))
        #expect(!WordCorrectionAppleReviewRuntime.responseApproves("ERROR_CORRECTION."))
        #expect(!WordCorrectionAppleReviewRuntime.responseApproves("The answer is ERROR_CORRECTION"))
        #expect(!WordCorrectionAppleReviewRuntime.responseApproves(" error_correction "))
    }
}
