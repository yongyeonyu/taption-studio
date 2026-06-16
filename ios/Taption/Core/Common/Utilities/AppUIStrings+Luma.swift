import Foundation

extension AppUIStrings {
    static let lumaProjectPreparingMessage = "Preparing Luma project."
    static let lumaProjectReadyMessage = "Luma project ready."
    static let lumaProjectInjectedMessage = "Luma subtitles injected."
    static let lumaProjectUnavailableMessage = "Luma is hidden in the current product surface."
    static let lumaProjectPremiumRequiredMessage = "Luma is available in the paid beta surface."
    static let lumaProjectUnsupportedMessage = "Choose a LumaFusion backup file."
    static let lumaProjectInvalidMessage = "That LumaFusion project could not be read."
    static let lumaProjectNoSubtitleMessage = "Add subtitles before sending to Luma."
    static let lumaProjectNoVideoMessage = "Load a video before creating a Luma project."
    static let lumaProjectPhotosUnsupportedMessage = "Luma project export needs a Files video, not a Photos-only video."
    static let lumaProjectNoOverlayTrackMessage = "No usable Luma overlay row was found."
    static let lumaProjectChooseOverlayPromptTitle = "Choose Luma Overlay Row"
    static let lumaProjectChooseOverlayPromptMessage = "Pick the overlay row for subtitle injection. taption will save a copy and keep the original untouched."
    static let lumaProjectCreateRowPromptTitle = "Create Luma Overlay Row"
    static let lumaProjectCreateRowPromptMessage = "No empty overlay row was found. Create a new overlay row in the duplicated project?"
    static let lumaProjectConfirmRowPromptTitle = "Confirm Luma Overlay Row"
    static let lumaProjectConfirmRowPromptMessage = "taption found one empty overlay row. Confirm the duplicated project should use it for subtitle injection."
    static let lumaProjectExportCompletedMessage = "Luma export completed."
    static let lumaProjectExportCancelledMessage = "Luma export cancelled."
    static let lumaExportConfirmTitle = "LumaFusion Export"
    static let lumaExportConfirmMessage = "Would you like to export this project as a LumaFusion package (.lfpackage)?"
    static let lumaExportConfirmButton = "Export"

    static func lumaProjectFailed(_ reason: String) -> String {
        "Luma project failed: \(reason)"
    }

    static func lumaProjectRowOptionTitle(_ offset: Int) -> String {
        "Overlay Row \(offset)"
    }

    static func lumaProjectRowOptionDetail(_ count: Int) -> String {
        "\(count) subtitle cues will be added on one row."
    }

    static let lumaProjectCreateRowOptionTitle = "Create New Overlay Row"
    static let lumaProjectCreateRowOptionDetail = "Create a fresh overlay row and place every subtitle on that row."
}
