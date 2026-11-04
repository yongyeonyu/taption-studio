import Foundation
import TaptionAvatarPolicy

/// Avatar Packs copy (`AVTPCK1104`). English is the source; Korean is authored
/// in `Language/screens/avatar_pack.json`.
extension AppUIStrings {
    static let projectMenuAvatarPacks = "Avatar Packs"
    static let avatarPackManagerTitle = "Avatar Packs"
    static let avatarPackManagerIntro =
        "Your imported avatar packs. Import a square sheet of any size, check how the 25 tiles sit, then save it to the library. Projects keep their own copy of every pack they use."
    static let avatarPackManagerEmptyMessage = "No imported avatar packs yet."
    static let avatarPackManagerLoadingMessage = "Reading avatar packs…"
    static let avatarPackManagerCloseButton = "Close"
    static let avatarPackManagerImportSheetButton = "Import Sheet"
    static let avatarPackManagerImportFileButton = "Import Pack File"
    static let avatarPackManagerUsedInProject = "Used in this project"
    static let avatarPackManagerTilesTemplate = "{talking} talking tiles · {expression} expression tiles"
    static let avatarPackManagerStaticPack = "Fixed only"
    static let avatarPackManagerRenameButton = "Rename"
    static let avatarPackManagerDuplicateButton = "Duplicate"
    static let avatarPackManagerExportButton = "Export"
    static let avatarPackManagerDeleteButton = "Delete"
    static let avatarPackManagerNameFieldTitle = "Pack name"
    static let avatarPackManagerNamePlaceholder = "Name"
    static let avatarPackManagerSaveNameButton = "Save Name"
    static let avatarPackManagerCreateCopyButton = "Create Copy"
    static let avatarPackManagerCancelButton = "Cancel"
    static let avatarPackManagerDeleteConfirmMessage =
        "Delete {name} from the library? If it came from sheet images in the Avatars folder, those images are deleted too. Projects that use it keep their own copy."
    static let avatarPackManagerDeleteConfirmButton = "Delete"
    static let avatarPackManagerKeepButton = "Keep"
    static let avatarPackManagerDeletedMessage = "Pack deleted from the library."
    static let avatarPackManagerRenamedMessage = "Pack renamed."
    static let avatarPackManagerDuplicatedMessage = "Copy added to the library."
    static let avatarPackManagerImportedPackMessage = "Pack added to the library."
    static let avatarPackManagerSavedMessage = "Sheet saved to the library."
    static let avatarPackManagerWorkingMessage = "Working…"
    static let avatarPackManagerRenderingMessage = "Rendering preview…"
    static let avatarPackManagerSavingMessage = "Saving pack…"
    static let avatarPackManagerExportingMessage = "Preparing pack file…"

    // Import draft
    static let avatarPackDraftTitle = "New Avatar Pack"
    static let avatarPackDraftIntro =
        "The sheet is split into 5 by 5 tiles. Move or resize all tiles together, or replace one tile with its own image. Nothing is changed until you save."
    static let avatarPackDraftTalkingSheet = "Talking sheet"
    static let avatarPackDraftExpressionSheet = "Expression sheet"
    static let avatarPackDraftAddExpressionButton = "Add Expression Sheet"
    static let avatarPackDraftRemoveExpressionButton = "Remove Expression Sheet"
    static let avatarPackDraftScaleLabel = "Size"
    static let avatarPackDraftOffsetXLabel = "Left and right"
    static let avatarPackDraftOffsetYLabel = "Up and down"
    static let avatarPackDraftResetButton = "Reset"
    static let avatarPackDraftReplaceTileButton = "Replace Tile {number}"
    static let avatarPackDraftClearTileButton = "Use Sheet Tile {number}"
    static let avatarPackDraftSaveButton = "Save to Library"
    static let avatarPackDraftCancelButton = "Discard"
    static let avatarPackDraftSourceTemplate = "Source {width} by {height} pixels"
    static let avatarPackDraftSourceDownsampled = "reduced to 1,800"
    static let avatarPackDraftSourceRotated = "rotation applied"
    static let avatarPackDraftSourceCropped = "cropped to square"
    static let avatarPackDraftTilesOKTemplate = "{count} tiles filled, all inside the safe circle"
    static let avatarPackDraftTilesIssueTemplate = "{count} tiles filled · {issues} need attention: {tiles}"
    static let avatarPackDraftOpaqueBackground =
        "The background is not transparent. Export the sheet as a PNG with transparency and import it again."
    static let avatarPackDraftTalkingTileOneEmpty = "Talking tile 1 is empty. Every pack needs it."
    static let avatarPackDraftTileTemplate = "Tile {number}"
    static let avatarPackDraftTileEmpty = "Empty"
    static let avatarPackDraftTileEdge = "Cut by the tile edge"
    static let avatarPackDraftTileCircle = "Outside the safe circle"
    static let avatarPackDraftTileReplaced = "Replaced"
    static let avatarPackDraftTileOK = "Inside the safe circle"
    static let avatarPackDraftShowSheetButton = "Show Whole Sheet"

    // Failures
    static let avatarPackFailureTemplate = "Could not finish: {reason}"
    static let avatarPackReasonUnreadable = "the file is not an image this app can read"
    static let avatarPackReasonFileTooLarge = "the file is larger than 64 MB"
    static let avatarPackReasonPixelsTooLarge = "the image is wider or taller than 8,192 pixels"
    static let avatarPackReasonPixelsTooSmall = "the image is smaller than 100 pixels"
    static let avatarPackReasonNotSquare = "the image is not square ({width} by {height})"
    static let avatarPackReasonRender = "the preview could not be rendered"
    static let avatarPackReasonNotPackFile = "this is not an avatar pack file"
    static let avatarPackReasonPackFileVersion = "this pack file was made by a newer version"
    static let avatarPackReasonPackFileDamaged = "the pack file is damaged"
    static let avatarPackReasonPackNotFound = "the pack is no longer in the library"
    static let avatarPackReasonEmptyName = "the name is empty"
    static let avatarPackReasonFreeSpace = "there is not enough free space"
    static let avatarPackReasonValidation = "the sheet does not meet the 1,800 pixel pack contract"

    static func avatarPackFailure(_ error: Error) -> (message: String, replacements: [String: String]) {
        var replacements: [String: String] = [:]
        let reason: String
        switch error {
        case let normalizer as SpeakerAvatarSheetNormalizerError:
            switch normalizer {
            case .unreadable: reason = avatarPackReasonUnreadable
            case .fileTooLarge: reason = avatarPackReasonFileTooLarge
            case .pixelDimensionsTooLarge: reason = avatarPackReasonPixelsTooLarge
            case .pixelDimensionsTooSmall: reason = avatarPackReasonPixelsTooSmall
            case let .notSquare(width, height):
                reason = avatarPackReasonNotSquare
                replacements = ["{width}": String(width), "{height}": String(height)]
            case .renderFailed: reason = avatarPackReasonRender
            }
        case let library as SpeakerAvatarPackLibraryError:
            switch library {
            case .packNotFound: reason = avatarPackReasonPackNotFound
            case .emptyName: reason = avatarPackReasonEmptyName
            case .notEnoughFreeSpace: reason = avatarPackReasonFreeSpace
            case .validation: reason = avatarPackReasonValidation
            case .file(let file):
                switch file {
                case .notAnAvatarPackFile: reason = avatarPackReasonNotPackFile
                case .unsupportedFormatVersion: reason = avatarPackReasonPackFileVersion
                case .fileTooLarge: reason = avatarPackReasonFileTooLarge
                case .validation: reason = avatarPackReasonValidation
                case .truncated, .corruptHeader, .sheetHashMismatch, .invalidManifest:
                    reason = avatarPackReasonPackFileDamaged
                }
            }
        case is SpeakerAvatarPackValidationError:
            reason = avatarPackReasonValidation
        default:
            reason = avatarPackReasonUnreadable
        }
        return (avatarPackFailureTemplate, ["{reason}": reason].merging(replacements) { _, new in new })
    }
}
