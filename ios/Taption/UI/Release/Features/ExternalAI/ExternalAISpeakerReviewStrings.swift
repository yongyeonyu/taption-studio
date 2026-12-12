import Foundation

/// English source copy for speaker review (ADR `BYOA1213P3`). Every value has
/// an entry with authored Korean in `Language/screens/settings.json`; the
/// summary, send, apply, stale and consent copy is shared with polish.
extension AppUIStrings {
    static let settingsAISpeakerReviewTitle = "Check Speakers"
    static let settingsAISpeakerReviewDetail = "Sends this project's subtitle text with anonymous speaker labels to Claude, which suggests rows whose speaker does not fit the conversation. Nothing changes until you apply them. Text and timing stay the same."
    static let settingsAISpeakerReviewRunningTemplate = "Checking speakers: {value1} of {value2}"
    static let settingsAISpeakerReviewNoChangesMessage = "No speaker changes suggested."
    static let settingsAISpeakerReviewAppliedTemplate = "Changed the speaker of {value1} subtitles. One Undo restores them."
    static let settingsAISpeakerReviewCancelledMessage = "Speaker check cancelled."
}
