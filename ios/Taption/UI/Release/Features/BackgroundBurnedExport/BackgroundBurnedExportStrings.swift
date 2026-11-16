import Foundation

/// Background burned-video export copy (`BGR920A001`). English is the source;
/// Korean is authored in `Language/screens/import_export.json`.
extension AppUIStrings {
    // Integrity and store failures recorded as a job's `lastError`; the store
    // actor writes them, so they stay nonisolated.
    nonisolated static let backgroundBurnedExportAudioIntegrityFailedMessage =
        "The continuous audio artifact failed integrity validation."
    nonisolated static let backgroundBurnedExportOutputIntegrityFailedMessage =
        "The assembled output failed integrity validation."
    nonisolated static let backgroundBurnedExportChunkIntegrityFailedMessage =
        "A checkpoint was missing or failed integrity validation."
    nonisolated static let backgroundBurnedExportStorageFailedMessage =
        "The export's working files could not be saved. Resume to try again."

    // A new export while a finished result is still not in Photos.
    static let backgroundBurnedExportUnsavedResultTitle = "Save the last video?"
    static let backgroundBurnedExportUnsavedResultMessage =
        "The last exported video is not saved to Photos. Save it or delete it before the new export starts."
    static let backgroundBurnedExportUnsavedResultFilesOnlyMessage =
        "The last exported video is still kept in FINALiER and cannot be saved to Photos. Delete it to start the new export, or cancel and share it first."
    static let backgroundBurnedExportDeleteResultTitle = "Delete video"
}
