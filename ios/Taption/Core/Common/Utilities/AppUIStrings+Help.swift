import Foundation

extension AppUIStrings {
    static let helpMenuTitle = "Help"
    static let helpScreenTitle = "Help Guide"
    static let helpScreenSubtitle = "Feature guide for the mobile subtitle editor."
    static let helpTopicsTitle = "Topics"
    static let helpVersionTitle = "Version"
    static let helpCloseTitle = "Done"
    static let helpOpenedMessage = "Help opened."
    static let subtitleLearningNoCaptionsMessage = "No captions are available to translate."
    static let subtitleLearningPreparingTranslationMessage = "Preparing translation…"
    static let subtitleLearningTranslationUnavailableMessage = "Translation is unavailable for this language pair."
    static let subtitleLearningOriginalCaptionsMessage = "Translation returned the original captions."
    static let subtitleLearningCaptionsChangedMessage = "Captions changed. Prepare bilingual export again."

    static func subtitleLearningBilingualReadyMessage(_ translatedCount: Int) -> String {
        "Bilingual export ready · \(translatedCount) translated captions"
    }

    // Owner-approved commercial-NLE UX candidate: keyboard shortcuts help.
    static let shortcutsHelpTitleKey = "shortcuts.help.title"
    static let shortcutsHelpTitle = "Keyboard Shortcuts"
    static let shortcutsHelpRowTitleKey = "shortcuts.help.row.title"
    static let shortcutsHelpRowTitle = "Keyboard Shortcuts"
    static let shortcutsHelpRowDetailKey = "shortcuts.help.row.detail"
    static let shortcutsHelpRowDetail = "View the hardware keyboard shortcut reference."
    static let shortcutsHelpRowActionKey = "shortcuts.help.row.action"
    static let shortcutsHelpRowAction = "View shortcuts"

    // Owner-approved commercial-NLE UX candidate: segment context menu.
    static let segmentContextMenuSplitTitle = "Split at playhead"
    static let segmentContextMenuAddMarkerTitle = "Add marker"
    static let segmentContextMenuDeleteMarkerTitle = "Delete marker"
    static let segmentContextMenuDeleteTitle = "Delete subtitle"

    static let subtitleRowMarkerFlagTitle = "Marker"
    // Owner P5': playhead knob long-press action popup.
    static let playheadKnobActionTitle = "Playhead Actions"
    static let playheadKnobAddMarkerMemoTitle = "Add Marker & Memo"
    static let playheadKnobEditMarkerMemoTitle = "Edit Marker & Memo"
    static let playheadKnobMoveMarkerTitle = "Move Marker"
    static let playheadKnobMoveMarkerHint = "Choose a marker to move here."
    static let playheadKnobMoveMarkerCollisionMessage = "A marker already exists at this frame."
    static let playheadKnobReRecognizeSubtitlesTitle = "Re-recognize subtitles from here"
    static let playheadKnobReRecognizeClipBoundariesTitle = "Re-recognize clip boundaries from here"
    static let playheadKnobReRecognizeVADTitle = "Re-recognize VAD from here"
    static let playheadKnobReRecognizeUnavailableHint = "Coming soon"
    static let markerMemoTitle = "Marker Memo"
    static let markerMemoPlaceholder = "Add a note for this marker"
    static let markerMemoCancelTitle = "Cancel"
    static let markerMemoSaveTitle = "Save"
    static let markerKindMemoTitle = "Memo"
    static let markerChapterFieldTitle = "Chapter"
    static let markerChapterPlaceholder = "YouTube chapter title"
    static let clipBoundaryNotJoinableMessage = "This boundary joins separate clips and cannot be deleted."
    static let chapterExportCopyTitle = "Copy"
    static let chapterExportCloseTitle = "Close"
    /// Shared by the chapter-list menu item and the panel's own header.
    static let chapterListTitle = "Chapter List"
    static let chapterListEmptyMessage = "No chapters yet. A chapter is a timeline marker with a title. Add one at the playhead below, then tap the marker on the timeline to rename it."
    static let chapterListAddAtPlayheadTitle = "Add chapter here"
    static let chapterDefaultTitlePrefix = "Chapter"
    static let chapterCopiedForYouTubeMessage = "Chapters copied for YouTube."
    static let chapterNavigationListCopiedMessage = "Chapter list copied."
}
