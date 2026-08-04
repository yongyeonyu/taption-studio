import Foundation

/// UserDefaults-backed persistence for the Auto Caption (자동 자막) menu's own
/// preferences. Kept beside `ClipAnalysisSettingsStore` and out of
/// `EditorInterfaceSettings` (whose Codable surface is large and fragile).
///
/// Owner 2026-08-04 item 4: 컷·공백 정렬 used to be a one-shot command button.
/// It is a persisted switch now, and Auto Caption reads it when a run starts.
enum AutoCaptionSettingsStore {
    private static let cutGapAlignmentKey = "taption.autoCaption.alignCutsAndGapsOnStart"

    /// Default OFF: the alignment used to require an explicit tap, so a stored
    /// preference is the only thing that may arm it.
    static func loadCutGapAlignmentEnabled(
        defaults: UserDefaults = .standard
    ) -> Bool {
        defaults.bool(forKey: cutGapAlignmentKey)
    }

    static func saveCutGapAlignmentEnabled(
        _ value: Bool,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(value, forKey: cutGapAlignmentKey)
    }
}
