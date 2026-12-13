import Foundation

/// English source copy for glossary proposals (ADR `BYOA1213P3`). Every value
/// has an entry with authored Korean in `Language/screens/settings.json`; the
/// summary, send, apply, stale and consent copy is shared with polish.
extension AppUIStrings {
    static let settingsAIGlossaryTitle = "Suggest Glossary"
    static let settingsAIGlossaryDetail = "Sends this project's subtitle text to Claude, which suggests misspelled names and terms. Applied terms are added to the correction note; subtitles do not change until you apply the note."
    static let settingsAIGlossaryRunningTemplate = "Finding terms: {value1} of {value2}"
    static let settingsAIGlossaryNoChangesMessage = "No new terms suggested."
    static let settingsAIGlossaryAppliedTemplate = "Added {value1} terms to the correction note."
    static let settingsAIGlossaryCancelledMessage = "Glossary suggestion cancelled."
    static let settingsAIGlossaryOccurrencesTemplate = "{value1} times"
}
