import Foundation

/// Lightweight UserDefaults-backed persistence for the "클립 분석" (clip analysis)
/// controls. Kept out of `EditorInterfaceSettings` (whose Codable surface is large
/// and fragile) since these are simple standalone preferences.
enum ClipAnalysisSettingsStore {
    static let minimumPrecisionStep = -10
    static let maximumPrecisionStep = 10
    static var defaultPrecisionStep: Int {
        TaptionFactoryDefaults.current.clipAnalysisPrecisionStep
    }

    private static let precisionKey = "taption.clipAnalysis.precisionStep"
    private static let autoCutKey = "taption.clipAnalysis.autoCutDuringVAD"
    private static let subtitleAutoSnapKey = "taption.clipAnalysis.subtitleAutoSnapToCut"

    static func clampedPrecisionStep(_ value: Int) -> Int {
        min(maximumPrecisionStep, max(minimumPrecisionStep, value))
    }

    static func loadPrecisionStep() -> Int {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: precisionKey) != nil else { return defaultPrecisionStep }
        return clampedPrecisionStep(defaults.integer(forKey: precisionKey))
    }

    static func savePrecisionStep(_ value: Int) {
        UserDefaults.standard.set(clampedPrecisionStep(value), forKey: precisionKey)
    }

    static func loadAutoCutEnabled() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: autoCutKey) != nil else {
            return TaptionFactoryDefaults.current.autoCutBoundaryDuringVADEnabled
        }
        return defaults.bool(forKey: autoCutKey)
    }

    static func saveAutoCutEnabled(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: autoCutKey)
    }

    /// Subtitle auto-snap to cut boundaries (owner: 컷분석 메뉴 "자막 자동 스냅").
    /// Default ON — a subtitle edge near a new cut aligns onto the boundary.
    static func loadSubtitleAutoSnapEnabled() -> Bool {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: subtitleAutoSnapKey) != nil else {
            return TaptionFactoryDefaults.current.subtitleAutoSnapToCutEnabled
        }
        return defaults.bool(forKey: subtitleAutoSnapKey)
    }

    static func saveSubtitleAutoSnapEnabled(_ value: Bool) {
        UserDefaults.standard.set(value, forKey: subtitleAutoSnapKey)
    }
}
