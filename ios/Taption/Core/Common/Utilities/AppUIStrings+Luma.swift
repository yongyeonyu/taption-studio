import Foundation

extension AppUIStrings {
    static let lumaProjectPreparingMessage = "Preparing Luma project."
    static let lumaProjectReadyMessage = "Luma project ready."
    static let lumaProjectInjectedMessage = "Luma subtitles injected."
    static let lumaProjectUnavailableMessage = "Luma is hidden in the current product surface."
    static let lumaProjectUnsupportedMessage = "Choose a LumaFusion backup file."
    static let lumaProjectInvalidMessage = "That LumaFusion project could not be read."
    static let lumaProjectNoSubtitleMessage = "Add subtitles before sending to Luma."
    static let lumaProjectNoVideoMessage = "Load a video before creating a Luma project."
    static let lumaProjectPhotosUnsupportedMessage = "Luma project export needs a Files video, not a Photos-only video."
    static let lumaProjectPhotosClipUnsupportedMessage = "A Photos clip on the timeline cannot travel inside a LumaFusion package. Replace it with a Files video and export again."
    static let lumaProjectSourceUnreadableTemplate = "{file} could not be read. Open the video from Files again, then export."
    static let lumaProjectMediaTooLargeTemplate = "{file} is larger than 4 GB, which a LumaFusion package cannot store. Split or convert the video, then export."
    static let lumaProjectPackageTooLargeMessage = "This timeline needs more than 4 GB of video, which a LumaFusion package cannot store. Export fewer clips or convert the videos, then export."
    static let lumaProjectNeedsFreeSpaceTemplate = "The LumaFusion package needs {required} of free space. Only {available} is available. Free up space and try again."
    static let lumaProjectPackagingProgressTitle = "Building LumaFusion package"
    static let lumaProjectPackagingProgressDetail = "taption is copying the video into the LumaFusion package."
    static let lumaProjectPackagingInProgressMessage = "A LumaFusion package is already being built."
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

    static func lumaProjectSourceUnreadableMessage(_ filename: String) -> String {
        lumaProjectSourceUnreadableTemplate.replacingOccurrences(of: "{file}", with: filename)
    }

    static func lumaProjectMediaTooLargeMessage(_ filename: String) -> String {
        lumaProjectMediaTooLargeTemplate.replacingOccurrences(of: "{file}", with: filename)
    }

    static func lumaProjectNeedsFreeSpaceMessage(
        requiredSize: String,
        availableSize: String
    ) -> String {
        lumaProjectNeedsFreeSpaceTemplate
            .replacingOccurrences(of: "{required}", with: requiredSize)
            .replacingOccurrences(of: "{available}", with: availableSize)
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
