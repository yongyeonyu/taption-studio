import Testing
#if canImport(FoundationModels)
import FoundationModels
#endif
@testable import Taption

struct WordCorrectionAppleReviewRuntimeTests {
    @Test @MainActor func physicalAppleAvailabilityAndReviewAreAccounted() async {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            let availability = String(describing: model.availability)
            let supported = model.supportsLocale(Locale(identifier: "en"))
            let approved = await WordCorrectionAppleReviewRuntime.approve(from: "teh", to: "the",
                context: "Please read teh next word.", language: "eng")
            print("COR004F310 Apple device probe: availability=\(availability); english_supported=\(supported); approved=\(approved)")
            // A PASS here accounts for availability/fallback, not AI quality.
            #expect(!approved || (model.availability == .available && supported))
            return
        }
        #endif
        print("COR004F310 Apple device probe: unsupported_os_or_sdk")
    }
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
