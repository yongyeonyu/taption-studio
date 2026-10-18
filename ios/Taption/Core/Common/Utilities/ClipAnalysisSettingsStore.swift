import Foundation

/// Lightweight UserDefaults-backed persistence for the "클립 분석" (clip analysis)
/// controls. Kept out of `EditorInterfaceSettings` (whose Codable surface is large
/// and fragile) since these are simple standalone preferences.
enum ClipAnalysisSettingsStore {
    static let minimumPrecisionStep = -10
    static let maximumPrecisionStep = 10
    /// CUT015E six-step product ladder: the Pareto-selected engine levels
    /// (docs/product_behavior/CUT_ANALYSIS_LEVEL_CONTRACT.md). Lower steps run
    /// faster; each higher step adds exact-frame boundaries at a cost that is
    /// never lower. Persisted values remain engine levels (-10...10).
    static let selectablePrecisionSteps = [-1, 0, 1, 2, 3, 4]
    private static let rawLevels = [-8, -3, 5, 6, 8, 9]
    static var defaultPrecisionStep: Int {
        TaptionFactoryDefaults.current.clipAnalysisPrecisionStep
    }

    private static let precisionKey = "taption.clipAnalysis.precisionStep"
    private static let autoCutKey = "taption.clipAnalysis.autoCutDuringVAD"
    private static let subtitleAutoSnapKey = "taption.clipAnalysis.subtitleAutoSnapToCut"
    private static let silenceCutSplitKey = "taption.clipAnalysis.silenceCutSplit"
    private static let silenceCutAutoDeleteKey = "taption.clipAnalysis.silenceCutAutoDelete"
    private static let silenceCutMinimumSecondsKey = "taption.clipAnalysis.silenceCutMinimumSeconds"
    private static let silenceCutSpeechGuardSecondsKey = "taption.clipAnalysis.silenceCutSpeechGuardSeconds"

    static func loadSilenceCutMinimumSeconds(defaults: UserDefaults = .standard) -> Double {
        guard let value = defaults.object(forKey: silenceCutMinimumSecondsKey)
            as? Double else { return SilenceCutFramePolicy.defaultMinimumSilenceSeconds }
        return SilenceCutFramePolicy.normalizedMinimumSilenceSeconds(value)
    }

    static func saveSilenceCutMinimumSeconds(_ value: Double, defaults: UserDefaults = .standard) {
        defaults.set(
            SilenceCutFramePolicy.normalizedMinimumSilenceSeconds(value),
            forKey: silenceCutMinimumSecondsKey
        )
    }

    static func loadSilenceCutSpeechGuardSeconds(defaults: UserDefaults = .standard) -> Double {
        guard let value = defaults.object(forKey: silenceCutSpeechGuardSecondsKey)
            as? Double else { return SilenceCutFramePolicy.defaultSpeechGuardSeconds }
        return SilenceCutFramePolicy.normalizedSpeechGuardSeconds(value)
    }

    static func saveSilenceCutSpeechGuardSeconds(_ value: Double, defaults: UserDefaults = .standard) {
        defaults.set(
            SilenceCutFramePolicy.normalizedSpeechGuardSeconds(value),
            forKey: silenceCutSpeechGuardSecondsKey
        )
    }

    /// `defaults` is injectable so a ContentViewModel built on an isolated suite
    /// (tests, `autoCaptionPreferenceDefaults`) never reads or writes the shared
    /// `.standard` domain; production callers keep the default.
    static func loadSilenceCutSplitEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: silenceCutSplitKey)
            || loadSilenceCutAutoDeleteEnabled(defaults: defaults)
    }

    static func saveSilenceCutSplitEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: silenceCutSplitKey)
        if !enabled { saveSilenceCutAutoDeleteEnabled(false, defaults: defaults) }
    }

    static func loadSilenceCutAutoDeleteEnabled(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: silenceCutAutoDeleteKey)
    }

    static func saveSilenceCutAutoDeleteEnabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: silenceCutAutoDeleteKey)
        if enabled { defaults.set(true, forKey: silenceCutSplitKey) }
    }

    static func clampedPrecisionStep(_ value: Int) -> Int {
        min(maximumPrecisionStep, max(minimumPrecisionStep, value))
    }

    static func nextPrecisionStep(from displayStep: Int, increasing: Bool) -> Int? {
        let current = min(4, max(-1, displayStep))
        return increasing
            ? selectablePrecisionSteps.first { $0 > current }
            : selectablePrecisionSteps.last { $0 < current }
    }

    static func rawPrecision(forDisplayStep step: Int) -> Int {
        rawLevels[min(4, max(-1, step)) + 1]
    }

    /// Maps any engine level to the product step with the same measured
    /// exact-frame recall: legacy -5...+3 found the same boundaries as -3,
    /// and +10 is folded into the most sensitive retained step.
    static func displayStep(forRawPrecision raw: Int) -> Int {
        switch clampedPrecisionStep(raw) {
        case ..<(-5): return -1
        case -5...3: return 0
        case 4...5: return 1
        case 6...7: return 2
        case 8: return 3
        default: return 4
        }
    }

    /// The engine level actually analysed for a stored or requested value.
    static func productPrecisionStep(forRawPrecision raw: Int) -> Int {
        rawPrecision(forDisplayStep: displayStep(forRawPrecision: raw))
    }

    static func loadPrecisionStep(defaults: UserDefaults = .standard) -> Int {
        guard defaults.object(forKey: precisionKey) != nil else { return defaultPrecisionStep }
        return clampedPrecisionStep(defaults.integer(forKey: precisionKey))
    }

    static func savePrecisionStep(_ value: Int, defaults: UserDefaults = .standard) {
        defaults.set(clampedPrecisionStep(value), forKey: precisionKey)
    }

    static func loadAutoCutEnabled(defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: autoCutKey) != nil else {
            return TaptionFactoryDefaults.current.autoCutBoundaryDuringVADEnabled
        }
        return defaults.bool(forKey: autoCutKey)
    }

    static func saveAutoCutEnabled(_ value: Bool, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: autoCutKey)
    }

    /// Subtitle auto-snap to cut boundaries (owner: 컷분석 메뉴 "자막 자동 스냅").
    /// Default ON — a subtitle edge near a new cut aligns onto the boundary.
    static func loadSubtitleAutoSnapEnabled(defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: subtitleAutoSnapKey) != nil else {
            return TaptionFactoryDefaults.current.subtitleAutoSnapToCutEnabled
        }
        return defaults.bool(forKey: subtitleAutoSnapKey)
    }

    static func saveSubtitleAutoSnapEnabled(_ value: Bool, defaults: UserDefaults = .standard) {
        defaults.set(value, forKey: subtitleAutoSnapKey)
    }
}
