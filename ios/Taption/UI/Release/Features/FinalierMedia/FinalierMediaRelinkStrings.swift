import Foundation
import FinalierPackageIO

/// Relink / Consolidate Media copy. English is the source; Korean is authored
/// in `Language/screens/pkg_b.json`.
extension AppUIStrings {
    static let finalierMediaRelinkTitle = "Missing Media"
    static let finalierMediaRelinkMessage =
        "These media files could not be found. Locate each file to reconnect it. Timeline frames and subtitles stay exactly as saved."
    static let finalierMediaRelinkLocateButton = "Locate…"
    static let finalierMediaRelinkLaterButton = "Later"
    static let finalierMediaConsolidateButton = "Consolidate Media"
    static let finalierMediaConsolidateMessage =
        "Copy every linked media file into the project so it opens on any device. Originals are not changed."
    static let finalierMediaRelinkWorkingMessage = "Reconnecting media…"
    static let finalierMediaConsolidateWorkingMessage = "Copying media into the project ({current}/{total})…"
    static let finalierMediaRelinkDoneMessage = "Media reconnected. The project was reopened."
    static let finalierMediaConsolidateDoneMessage = "Media copied into the project. The project was reopened."
    static let finalierMediaRelinkRejectedDurationMessage =
        "This file has a different length ({found} frames instead of {expected}). Choose the original or an identical copy."
    static let finalierMediaRelinkRejectedFrameRateMessage =
        "This file has a different frame rate ({found} instead of {expected}). Choose the original or an identical copy."
    static let finalierMediaRelinkRejectedNoVideoMessage =
        "This file has no video track. Choose the original video file."
    static let finalierMediaRelinkManagedCopyPresentMessage =
        "This media is already inside the project. There is nothing to reconnect."
    static let finalierMediaRelinkWarningDimensionsMessage =
        "Reconnected, but the picture size differs from the original."
    static let finalierMediaRelinkWarningContentMessage =
        "Reconnected, but the file contents differ from the original."
    static let finalierMediaNothingToConsolidateMessage = "Every media file is already inside the project."
    static let finalierMediaInsufficientStorageMessage =
        "Not enough free space to copy the media into the project."
    static let finalierMediaLastKnownPathLabel = "Last seen: {path}"

    /// Catalog source template plus its replacements, so the view localizes the
    /// template and substitutes afterwards.
    static func finalierMediaRelinkFailure(_ error: Error) -> (message: String, replacements: [String: String]) {
        if let relink = error as? FinalierMediaRelinkError {
            switch relink {
            case .durationMismatch(let expected, let found):
                return (finalierMediaRelinkRejectedDurationMessage,
                        ["{expected}": String(expected), "{found}": found.map(String.init) ?? "?"])
            case .frameRateMismatch(let expected, let found):
                return (finalierMediaRelinkRejectedFrameRateMessage,
                        ["{expected}": expected, "{found}": found ?? "?"])
            case .noVideoTrack: return (finalierMediaRelinkRejectedNoVideoMessage, [:])
            case .managedCopyPresent: return (finalierMediaRelinkManagedCopyPresentMessage, [:])
            case .fileMissing(let name): return (projectLoadFailed(name), [:])
            case .recordNotFound: return (projectLoadFailed("media record"), [:])
            case .nothingToConsolidate: return (finalierMediaNothingToConsolidateMessage, [:])
            case .recordReferenced: return (finalierMediaManagerRejectedReferencedMessage, [:])
            case .managedRemovalUnsupported: return (finalierMediaManagerRejectedManagedMessage, [:])
            }
        }
        if let packageError = error as? FinalierPackageError,
           case .insufficientStorage = packageError {
            return (finalierMediaInsufficientStorageMessage, [:])
        }
        return (projectLoadFailed(error.localizedDescription), [:])
    }
}
