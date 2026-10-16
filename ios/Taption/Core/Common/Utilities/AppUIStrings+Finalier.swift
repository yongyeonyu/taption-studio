import Foundation

/// User-facing copy for the `.finalier` project package (open failures,
/// recovery notices, sibling-version prompt, sharing). English is the source;
/// Korean is authored in `Language/screens/projects.json`.
extension AppUIStrings {
    static let finalierOpenNotAPackageMessage = "This is not a FINALiER project."
    static let finalierOpenNewerFormatMessage =
        "This project was saved by a newer version of FINALiER. Update the app to open it."
    static let finalierOpenUnavailableMessage =
        "This project is still downloading from iCloud. Try again in a moment."
    static let finalierOpenNoValidVersionMessage =
        "This project has no readable saved version. Damaged versions were set aside inside the project."
    static let finalierQuarantinedMessage =
        "A damaged newer save was set aside. The previous saved version was opened."
    static let finalierMediaNeedsRelinkMessage =
        "Some media files could not be found. The timeline and subtitles are intact."
    static let finalierConflictTitle = "Another version of this project exists"
    static let finalierConflictMessage =
        "Another device saved a different version of this project. You can open that version as a separate copy."
    static let finalierConflictOpenCopyButton = "Open Other Version as Copy"
    static let finalierConflictKeepButton = "Keep This Version"
    static func finalierConflictCopyFailed(_ reason: String) -> String {
        "The other version could not be opened as a copy: \(reason)"
    }

    static func finalierOpenFailureMessage(_ failure: FinalierOpenFailure) -> String {
        switch failure {
        case .notAPackage: return finalierOpenNotAPackageMessage
        case .newerFormat: return finalierOpenNewerFormatMessage
        case .unavailable: return finalierOpenUnavailableMessage
        case .noValidGeneration: return finalierOpenNoValidVersionMessage
        case .invalid(let reason): return projectLoadFailed(reason)
        case .cancelled: return ""
        }
    }
}
