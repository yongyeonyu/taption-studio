import Foundation

/// Review Package copy (`REVPKG1104`). English is the source; Korean is authored
/// in `Language/screens/review_pkg.json`.
extension AppUIStrings {
    static let projectMenuReviewPackage = "Review Package"
    static let reviewPackageTitle = "Review Package"
    static let reviewPackageIntro =
        "Export one file a reviewer opens in a browser, without FINALiER. They write comments and send back a comments file you import here."
    static let reviewPackageNoProjectMessage =
        "Open or save a project first. A review package is built from the saved project."
    static let reviewPackageHelpPracticeMessage = "The Help practice session cannot be exported."
    static let reviewPackageCloseButton = "Close"

    static let reviewPackageContentsTitle = "Package contents"
    static let reviewPackageIncludeCaptionsToggle = "Include caption text"
    static let reviewPackageIncludeMediaToggle = "Include media files"
    static let reviewPackageContentsBase =
        "The package will contain the project name, cue numbers, timecodes, frame numbers, findings and a fingerprint of each caption."
    static let reviewPackageContentsCaptions = "Caption text and speaker names are included."
    static let reviewPackageContentsNoCaptions = "Caption text, speaker names and transcript words stay out."
    static let reviewPackageContentsMediaTemplate =
        "The media on the timeline is copied in: {count} files, {bytes}. The package becomes a zip."
    static let reviewPackageContentsNoMedia = "No media file is included."
    static let reviewPackageContentsMediaUnavailable = "No media file on the timeline can be read right now."
    static let reviewPackageExportButton = "Export Package…"
    static let reviewPackageSavingMessage = "Saving the project first…"
    static let reviewPackageBuildingMessage = "Building the package…"
    static let reviewPackageSaveFailedMessage = "The project could not be saved, so nothing was exported."
    static let reviewPackageExportFailedTemplate = "The package could not be built: {reason}"
    static let reviewPackageExportedTemplate = "Package ready: {file}"
    static let reviewPackageInsufficientSpaceTemplate = "Packaging these media files needs {size} of free space, so nothing was exported."
    static let reviewPackageMediaUnreadableTemplate = "The media file {name} could not be read, so nothing was exported."
    static let reviewPackageZipFailedTemplate = "The zip could not be created: {reason}"
    static let reviewPackageExportCancelledMessage = "Export cancelled. Nothing was exported."

    static let reviewPackageCommentsTitle = "Reviewer comments"
    static let reviewPackageImportButton = "Import Comments…"
    static let reviewPackageClearButton = "Remove Imported Comments"
    static let reviewPackageCommentsEmpty = "No comments imported yet."
    static let reviewPackageImportSummaryTemplate = "Imported {accepted} comments, {rejected} rejected."
    static let reviewPackageImportWrongProject = "This comments file belongs to another project and was not imported."
    static let reviewPackageImportMalformed = "This file is not a FINALiER comments file."
    static let reviewPackageImportTooLarge = "This comments file is too large to import."
    static let reviewPackageImportNewer = "This comments file was written by a newer FINALiER."
    static let reviewPackageImportStoreFailedTemplate = "The comments could not be stored: {reason}"
    static let reviewPackageCommentsRemovedMessage = "Imported comments removed. The project was not changed."
    static let reviewPackageConflictNote =
        "A comment marked changed or missing refers to a caption edited after the export. Nothing in the project was changed."
    static let reviewPackageStatusCurrent = "Current"
    static let reviewPackageStatusChanged = "Caption changed since export"
    static let reviewPackageStatusVanished = "Caption no longer exists"
    static let reviewPackageStatusGeneral = "General comment"
    static let reviewPackageCueTemplate = "Cue {cue}"
    static let reviewPackageFramesTemplate = "frames {start} to {end}"
    static let reviewPackageReviewerUnknown = "Reviewer"

    // Page copy the reviewer sees in the browser.
    static let reviewPackageHTMLTitleTemplate = "{project} · Review"
    static let reviewPackageHTMLIntro =
        "Open this file anywhere. Write your comments, press Save comments, and send the downloaded file back."
    static let reviewPackageHTMLExportedAtTemplate = "Exported {date}"
    static let reviewPackageHTMLCaptionsExcluded = "Caption text was not included in this package."
    static let reviewPackageHTMLReviewerLabel = "Your name"
    static let reviewPackageHTMLGeneralLabel = "General comment"
    static let reviewPackageHTMLCommentPlaceholder = "Comment on this caption"
    static let reviewPackageHTMLFramesTemplate = "frames {start} to {end}"
    static let reviewPackageHTMLSaveButton = "Save comments"
    static let reviewPackageHTMLSavedNoteTemplate =
        "If the download did not start, copy the text below into a file named {file}."
    static let reviewPackageHTMLNoCues = "This project has no captions to review."
    static let reviewPackageHTMLMediaLabel = "Media"
    static let reviewPackageHTMLCueCountTemplate = "{count} cues"
}

extension ReviewPackageCopy {
    /// Resolves the page copy in the app's language.
    static func resolved(_ localization: AppUILocalization) -> ReviewPackageCopy {
        var copy = ReviewPackageCopy()
        copy.language = localization.language.rawValue
        copy.titleTemplate = localization.text(AppUIStrings.reviewPackageHTMLTitleTemplate)
        copy.intro = localization.text(AppUIStrings.reviewPackageHTMLIntro)
        copy.exportedAtTemplate = localization.text(AppUIStrings.reviewPackageHTMLExportedAtTemplate)
        copy.captionsExcluded = localization.text(AppUIStrings.reviewPackageHTMLCaptionsExcluded)
        copy.reviewerLabel = localization.text(AppUIStrings.reviewPackageHTMLReviewerLabel)
        copy.generalLabel = localization.text(AppUIStrings.reviewPackageHTMLGeneralLabel)
        copy.commentPlaceholder = localization.text(AppUIStrings.reviewPackageHTMLCommentPlaceholder)
        copy.framesTemplate = localization.text(AppUIStrings.reviewPackageHTMLFramesTemplate)
        copy.saveButton = localization.text(AppUIStrings.reviewPackageHTMLSaveButton)
        copy.savedNoteTemplate = localization.text(AppUIStrings.reviewPackageHTMLSavedNoteTemplate)
        copy.noCues = localization.text(AppUIStrings.reviewPackageHTMLNoCues)
        copy.mediaLabel = localization.text(AppUIStrings.reviewPackageHTMLMediaLabel)
        copy.cueCountTemplate = localization.text(AppUIStrings.reviewPackageHTMLCueCountTemplate)
        copy.localize = { source, replacements in
            localization.text(source, replacements: replacements)
        }
        return copy
    }
}
