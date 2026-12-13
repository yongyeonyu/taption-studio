import Foundation

/// English source copy for emphasis proposals (`EMPHDS1213` stage 3). Every
/// value has an entry with authored Korean in `Language/screens/settings.json`;
/// the summary, send, apply, stale and consent copy is shared with polish.
extension AppUIStrings {
    static let settingsAIEmphasisTitle = "Emphasis"
    static let settingsAIEmphasisDetail = "Sends this project's subtitle text to Claude, which suggests up to two words or phrases per line to emphasize. Nothing changes until you apply them, and the words themselves stay the same."
    static let settingsAIEmphasisRunningTemplate = "Finding words to emphasize: {value1} of {value2}"
    static let settingsAIEmphasisNoChangesMessage = "No emphasis suggested."
    static let settingsAIEmphasisAppliedTemplate = "Emphasized {value1} phrases. One Undo removes them."
    static let settingsAIEmphasisCancelledMessage = "Emphasis search cancelled."
    static let settingsAIEmphasisStyleBold = "Bold"
    static let settingsAIEmphasisStyleItalic = "Italic"
    static let settingsAIEmphasisStyleUnderline = "Underline"
    static let settingsAIEmphasisStyleColor = "Color"
}
