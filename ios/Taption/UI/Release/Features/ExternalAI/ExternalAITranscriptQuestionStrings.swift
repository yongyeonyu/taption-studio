import Foundation

/// English source copy for transcript Q&A (`FEAT-028` Phase 4). Every value
/// has an entry with authored Korean in `Language/screens/settings.json`.
extension AppUIStrings {
    static let settingsAIQuestionTitle = "Ask About This Video"
    static let settingsAIQuestionDetail = "Sends your question and this project's subtitle text with line times to Claude, which points to the lines that answer it. Tap a result to move the playhead there; nothing in the project changes."
    static let settingsAIQuestionPlaceholder = "Question about the video"
    static let settingsAIQuestionAskTitle = "Ask"
    static let settingsAIQuestionRunningMessage = "Looking for the answer…"
    static let settingsAIQuestionNoMatchesMessage = "No line answers this question."
    static let settingsAIQuestionMissingMessage = "That line is no longer in the project."
    static let settingsAIQuestionCancelledMessage = "Question cancelled."
    static let settingsAIQuestionCloseTitle = "Close"
    static let settingsAIQuestionJumpHint = "Moves the playhead to this line."
}
