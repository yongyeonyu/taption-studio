import Foundation

/// English source copy for subtitle polish. Every value has an entry with
/// authored Korean in `Language/screens/settings.json`.
extension AppUIStrings {
    static let settingsAIPolishTitle = "Polish Subtitles"
    static let settingsAIPolishDetail = "Sends this project's subtitle text to Claude with your key and shows suggested corrections. Nothing changes until you apply them. Timing and speakers stay the same."
    static let settingsAIPolishPrepareTitle = "Review What Is Sent"
    static let settingsAIPolishSummaryTemplate = "{value1} subtitles ({value2} characters) will be sent to Claude. Your API account is billed."
    static let settingsAIPolishSendTitle = "Send"
    static let settingsAIPolishConsentMessage = "Turn on Allow External AI for This Project first."
    static let settingsAIPolishRunningTemplate = "Polishing: {value1} of {value2}"
    static let settingsAIPolishNoChangesMessage = "No corrections suggested."
    static let settingsAIPolishPartialTemplate = "Stopped early. {value1} of {value2} parts are done."
    static let settingsAIPolishApplyTemplate = "Apply {value1}"
    static let settingsAIPolishAppliedTemplate = "Corrected {value1} subtitles. One Undo restores them."
    static let settingsAIPolishStaleMessage = "The subtitles changed, so nothing was applied. Run it again."
    static let settingsAIPolishCancelledMessage = "Polishing cancelled."
}
