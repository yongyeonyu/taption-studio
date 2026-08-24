import Foundation

/// UserDefaults-backed persistence for the Auto Caption (자동 자막) menu's own
/// preferences. Kept beside `ClipAnalysisSettingsStore` and out of
/// `EditorInterfaceSettings` (whose Codable surface is large and fragile).
///
/// Owner 2026-08-04 item 4: 컷·공백 정렬 used to be a one-shot command button.
/// It is a persisted switch now, and Auto Caption reads it when a run starts.
enum AutoCaptionSettingsStore {
    private static let cutGapAlignmentKey = "taption.autoCaption.alignCutsAndGapsOnStart"

    static func loadCutGapAlignmentEnabled(
        defaults: UserDefaults = .standard
    ) -> Bool {
        guard defaults.object(forKey: cutGapAlignmentKey) != nil else {
            return TaptionFactoryDefaults.current.autoCaptionAlignsCutsAndGapsOnStart
        }
        return defaults.bool(forKey: cutGapAlignmentKey)
    }

    static func saveCutGapAlignmentEnabled(
        _ value: Bool,
        defaults: UserDefaults = .standard
    ) {
        defaults.set(value, forKey: cutGapAlignmentKey)
    }
}
