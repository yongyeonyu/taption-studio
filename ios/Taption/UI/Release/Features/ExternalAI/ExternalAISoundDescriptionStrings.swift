import Foundation

/// English source copy for sound descriptions (ADR `BYOA1213P3`). Every value
/// has an entry with authored Korean in `Language/screens/settings.json`; the
/// summary, send, apply, stale and consent copy is shared with polish.
extension AppUIStrings {
    static let settingsAISoundTitle = "Sound Descriptions"
    static let settingsAISoundDetail = "Listens to the project audio on this iPad for laughter, applause, cheering and music. Then sends only the kind of sound and the subtitle text at that moment to Claude, which words a short [cue] for the start of that subtitle. Audio never leaves the device; timing stays the same."
    static let settingsAISoundFindTitle = "Find Sounds"
    static let settingsAISoundFindingMessage = "Listening for sounds on this device…"
    static let settingsAISoundFoundTemplate = "Found {value1} sounds next to {value2} subtitles."
    static let settingsAISoundNoneFoundMessage = "No sounds found next to subtitles."
    static let settingsAISoundFailedMessage = "Couldn't read the project audio."
    static let settingsAISoundRunningTemplate = "Wording sounds: {value1} of {value2}"
    static let settingsAISoundNoChangesMessage = "No sound descriptions suggested."
    static let settingsAISoundAppliedTemplate = "Added sound descriptions to {value1} subtitles. One Undo restores them."
    static let settingsAISoundCancelledMessage = "Sound descriptions cancelled."
}
