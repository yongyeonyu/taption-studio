import Foundation

/// English source copy for Shorts span finding (`FEAT-028` Phase 4). Every
/// value has an entry with authored Korean in `Language/screens/settings.json`.
extension AppUIStrings {
    static let settingsAIShortsTitle = "Shorts Spans"
    static let settingsAIShortsDetail = "Sends this project's subtitle text with line times to Claude, which suggests up to three spans of 60 seconds or less that work as shorts. Spans you apply are marked with start and end markers; the video is not cut."
    static let settingsAIShortsRunningMessage = "Finding shorts spans…"
    static let settingsAIShortsNoChangesMessage = "No span stands alone as a short."
    static let settingsAIShortsAppliedTemplate = "Marked {value1} spans. Undo removes the markers in one step."
    static let settingsAIShortsCancelledMessage = "Shorts search cancelled."
}
