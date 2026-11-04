import Foundation

/// Media Manager copy (`MEDMGR1104`). English is the source; Korean is authored
/// in `Language/screens/pkg_b.json`.
extension AppUIStrings {
    static let projectMenuMediaManager = "Media Manager"
    static let finalierMediaManagerTitle = "Media Manager"
    static let finalierMediaManagerMessage =
        "Every media file this project knows about. Reconnect a missing file, copy linked files into the project, or remove references nothing on the timeline uses."
    static let finalierMediaManagerNoProjectMessage =
        "Open or save a project first. The Media Manager lists the media of the saved project."
    static let finalierMediaManagerEmptyMessage = "This project has no media files."
    static let finalierMediaManagerLoadingMessage = "Reading media…"
    static let finalierMediaManagerCloseButton = "Close"

    static let finalierMediaManagerStatusLinked = "Available"
    static let finalierMediaManagerStatusMissing = "Missing"
    static let finalierMediaManagerModeExternal = "Linked file"
    static let finalierMediaManagerModeManaged = "Inside project"
    static let finalierMediaManagerSavedAsCopyMessage = "The project was saved to your library as a new copy. Check the list and try again."
    static let finalierMediaManagerSavingMessage = "Saving the project first…"
    static let finalierMediaManagerSaveFailedMessage = "The project could not be saved, so nothing was changed."
    static let finalierMediaManagerReferenced = "On timeline"
    static let finalierMediaManagerUnused = "Not on timeline"
    static let finalierMediaManagerDurationTemplate = "{frames} frames · {fps} fps"
    static let finalierMediaManagerDurationUnknown = "Length unknown"
    static let finalierMediaManagerUnusedSectionTitle = "Not used on the timeline"
    static let finalierMediaManagerUnusedManagedNote =
        "A copy inside the project stays until a later version can remove its bytes safely."

    static let finalierMediaManagerRemoveButton = "Remove reference"
    static let finalierMediaManagerRemoveConfirmMessage =
        "Remove the project's reference to {name}? The file itself is not deleted."
    static let finalierMediaManagerRemoveConfirmButton = "Remove"
    static let finalierMediaManagerKeepButton = "Keep"
    static let finalierMediaManagerRemovedMessage = "Reference removed. The project was reopened."

    static let finalierMediaManagerCopyButton = "Copy into Project"
    static let finalierMediaManagerCancelCopyButton = "Cancel Copy"
    static let finalierMediaManagerCopyCancelledMessage = "Copy cancelled. The project was not changed."

    static let finalierMediaManagerCompareTitle = "Check before reconnecting"
    static let finalierMediaManagerCompareMessage =
        "The chosen file differs from what the project recorded. Reconnect only if this is the right file."
    static let finalierMediaManagerCompareRecordedColumn = "Project"
    static let finalierMediaManagerCompareCandidateColumn = "Chosen file"
    static let finalierMediaManagerFieldFileName = "File name"
    static let finalierMediaManagerFieldDuration = "Length (frames)"
    static let finalierMediaManagerFieldFrameRate = "Frame rate"
    static let finalierMediaManagerFieldGeometry = "Picture size"
    static let finalierMediaManagerFieldFingerprint = "Contents"
    static let finalierMediaManagerFieldUnknown = "Unknown"
    static let finalierMediaManagerProbeUnavailableWarning =
        "Length and frame rate could not be read from this file, so they were not checked."
    static let finalierMediaManagerConfirmRelinkButton = "Reconnect Anyway"
    static let finalierMediaManagerCancelRelinkButton = "Choose Another"

    static let finalierMediaManagerCacheTemplate = "Temporary files: {bytes} ({count} files)"
    static let finalierMediaManagerClearCacheButton = "Clear Temporary Files"

    static let finalierMediaManagerRejectedReferencedMessage =
        "This media is still used on the timeline and cannot be removed."
    static let finalierMediaManagerRejectedManagedMessage =
        "A copy inside the project cannot be removed yet."
}
