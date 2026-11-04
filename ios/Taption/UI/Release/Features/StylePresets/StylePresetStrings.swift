import Foundation

/// Style Presets and Brand Kit copy (`STYPRS1104`). English is the source;
/// Korean is authored in `Language/screens/subtitle_style.json`.
extension AppUIStrings {
    static let subtitleStylePresetsOverlayTitle = "Style Presets"
    static let subtitleStylePresetsDoneTitle = "Done"
    static let subtitleStylePresetsEmptyMessage =
        "Save the current style as a preset to reuse it later. Tap a preset to apply it."
    static let subtitleStylePresetNamePlaceholder = "Preset name"
    static let subtitleStylePresetApplyTitle = "Apply"
    static let subtitleStylePresetRenameTitle = "Rename"
    static let subtitleStylePresetDuplicateTitle = "Duplicate"
    static let subtitleStylePresetDeleteTitle = "Delete"
    static let subtitleStylePresetKeepTitle = "Keep"
    static let subtitleStylePresetDeleteConfirmTemplate = "Delete {name}?"
    static let subtitleStylePresetDuplicateNameTemplate = "{name} copy"
    static let subtitleStylePresetOptionsLabelTemplate = "Preset options for {name}"
    static let subtitleStylePresetRenameCancelLabel = "Cancel rename"
    static let subtitleStylePresetExportLabel = "Export Brand Kit"
    static let subtitleStylePresetImportLabel = "Import Brand Kit"
    static let subtitleStyleBrandKitFileName = "FINALiER Brand Kit"
    static let subtitleStylePresetImportedTemplate =
        "Imported {count} presets from {name}."
    static let subtitleStylePresetImportDroppedTemplate =
        "Imported {count} presets from {name}. {dropped} did not fit the preset limit."
    static let subtitleStylePresetImportFailedMessage =
        "This file is not a FINALiER Brand Kit."
    static let subtitleStylePresetImportTooLargeMessage =
        "This Brand Kit file is too large to import."
    static let subtitleStylePresetImportNewerMessage =
        "This Brand Kit was saved by a newer version of FINALiER. Update the app to import it."
    static let subtitleStylePresetLibraryNewerMessage =
        "Your presets were saved by a newer version of FINALiER and were left unchanged."
    static let subtitleStylePresetExportFailedMessage =
        "Couldn't export the Brand Kit. Please try again."
}
