import Foundation

/// Filler/silence cleanup copy (`AIASST1128`). English is the source; Korean is
/// authored in `Language/screens/speech_cleanup.json`.
extension AppUIStrings {
    static let projectMenuSpeechCleanup = "Fillers and Silences"
    static let speechCleanupTitle = "Fillers and Silences"
    static let speechCleanupIntro =
        "Found on this device from speech detection and captions; nothing is sent anywhere. The selected ranges are cut in one step that one undo restores."
    static let speechCleanupNoMediaMessage = "Open a video first."
    static let speechCleanupNeedsSpeechDetectionMessage =
        "Run speech detection (VAD) first, then open this again."
    static let speechCleanupHiddenClipsMessage =
        "Restore hidden clips and remove transitions first. Cuts are not proposed across them."
    static let speechCleanupAnalyzingMessage = "Looking for fillers and silences…"
    static let speechCleanupEmptyMessage = "No fillers or long silences were found."
    static let speechCleanupStaleMessage = "The project changed. Search again to get current candidates."
    static let speechCleanupFailedMessage = "The cut could not be applied. The timeline is unchanged."
    static let speechCleanupAppliedTemplate = "Cut {count} ranges ({seconds} s)."
    static let speechCleanupSummaryTemplate = "{selected} of {total} selected · {seconds} s to cut"

    static let speechCleanupKindFillerCue = "Filler line"
    static let speechCleanupKindFillerWord = "Filler word"
    static let speechCleanupKindLongSilence = "Long silence"
    static let speechCleanupKindSparseSpeech = "Sparse speech (review only)"

    static let speechCleanupCloseButton = "Close"
    static let speechCleanupCutButton = "Cut selected ranges"
    static let speechCleanupSelectAllButton = "Select all cut candidates"
    static let speechCleanupClearButton = "Clear selection"
    static let speechCleanupSearchAgainButton = "Search again"
    static let speechCleanupUndoButton = "Undo the cut"
    static let speechCleanupStripLabel = "Candidate strip"
    static let speechCleanupStripHint = "Drag across it to select the candidates it covers."
    static let speechCleanupRowHint = "Double-tap to select or deselect."
}
