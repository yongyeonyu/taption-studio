import Foundation

/// English source copy for publishing metadata (`FEAT-028` Phase 4). Every
/// value has an entry with authored Korean in `Language/screens/settings.json`;
/// the summary, send, apply, stale and consent copy is shared with polish.
extension AppUIStrings {
    static let settingsAIPublishingTitle = "Publishing Text"
    static let settingsAIPublishingDetail = "Sends this project's subtitle text with each line's start time to Claude, which suggests YouTube chapters, a title, a description and thumbnail copy. Chapters you apply become chapter markers; applied text is copied to the clipboard."
    static let settingsAIPublishingRunningMessage = "Writing publishing text…"
    static let settingsAIPublishingNoChangesMessage = "No publishing text suggested."
    static let settingsAIPublishingAppliedTemplate = "Applied {value1} items. Chapter markers undo with one Undo."
    static let settingsAIPublishingCancelledMessage = "Publishing text cancelled."
    static let settingsAIPublishingTitleLabel = "Title"
    static let settingsAIPublishingDescriptionLabel = "Description"
    static let settingsAIPublishingThumbnailLabel = "Thumbnail copy"
    static let settingsAIPublishingChapterLabel = "Chapter"
}
