import Foundation

/// English source copy for translation review. Every value has an entry with
/// authored Korean in `Language/screens/video_analysis.json`.
extension AppUIStrings {
    static let autoTranslationAIReviewTitle = "Review Translation with AI"
    static let autoTranslationAIReviewDetail = "Sends the selected translation and its original subtitles to Claude with your key and shows suggested rewrites. Nothing changes until you apply them. Original subtitles, timing and speakers stay the same."
    static let autoTranslationAIReviewPrepareTitle = "Review What Is Sent"
    static let autoTranslationAIReviewSummaryTemplate = "{value1} lines ({value2} characters) will be sent to Claude. Your API account is billed."
    static let autoTranslationAIReviewConsentMessage = "Turn on Allow External AI for This Project in AI settings first."
    static let autoTranslationAIReviewRunningTemplate = "Reviewing: {value1} of {value2}"
    static let autoTranslationAIReviewNoChangesMessage = "No rewrites suggested."
    static let autoTranslationAIReviewPartialTemplate = "Stopped early. {value1} of {value2} parts are done."
    static let autoTranslationAIReviewApplyTemplate = "Apply {value1}"
    static let autoTranslationAIReviewAppliedTemplate = "Rewrote {value1} translated lines."
    static let autoTranslationAIReviewStaleMessage = "The translation or subtitles changed, so nothing was applied. Run it again."
    static let autoTranslationAIReviewCancelledMessage = "Translation review cancelled."
}
