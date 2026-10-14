import Foundation

/// UserDefaults-backed persistence for the Auto Caption (자동 자막) menu's own
/// preferences. Kept beside `ClipAnalysisSettingsStore` and out of
/// `EditorInterfaceSettings` (whose Codable surface is large and fragile).
///
/// Owner 2026-08-04 item 4: 컷·공백 정렬 used to be a one-shot command button.
/// It is a persisted switch now, and Auto Caption reads it when a run starts.
enum AutoCaptionSettingsStore {
    private static let cutGapAlignmentKey = "taption.autoCaption.alignCutsAndGapsOnStart"
    private static let translationDefaultsKey = "taption.autoCaption.translationDefaults"
    private static let recognitionSelectionDefaultsKey = "taption.autoCaption.recognitionSelectionDefaults"
    static let translationProviderSelectionKey = "taption.autoCaption.translationProviderSelection"

    struct RecognitionSelectionDefaults: Codable, Equatable, Sendable {
        let modelSelectionOrder: [WhisperRecognitionModelID]
        let usesFullSTT2Comparison: Bool

        init(
            modelSelectionOrder: [WhisperRecognitionModelID],
            usesFullSTT2Comparison: Bool
        ) {
            self.modelSelectionOrder = SpeechRecognitionModelSlotOrderPolicy.normalized(
                modelSelectionOrder
            )
            self.usesFullSTT2Comparison = usesFullSTT2Comparison
                && self.modelSelectionOrder.count > 1
        }
    }

    static func loadRecognitionSelectionDefaults(
        defaults: UserDefaults = .standard
    ) -> RecognitionSelectionDefaults? {
        guard let data = defaults.data(forKey: recognitionSelectionDefaultsKey),
              let saved = try? JSONDecoder().decode(RecognitionSelectionDefaults.self, from: data) else {
            return nil
        }
        return RecognitionSelectionDefaults(
            modelSelectionOrder: saved.modelSelectionOrder,
            usesFullSTT2Comparison: saved.usesFullSTT2Comparison
        )
    }

    static func saveRecognitionSelectionDefaults(
        modelSelectionOrder: [WhisperRecognitionModelID],
        usesFullSTT2Comparison: Bool,
        defaults: UserDefaults = .standard
    ) {
        let value = RecognitionSelectionDefaults(
            modelSelectionOrder: modelSelectionOrder,
            usesFullSTT2Comparison: usesFullSTT2Comparison
        )
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: recognitionSelectionDefaultsKey)
        }
    }

    private struct TranslationDefaults: Codable {
        let isEnabled: Bool
        let outputStyle: SubtitleTranslationOutputStyle
        let providerID: SubtitleTranslationProviderID
        let targetLanguageTags: [String]
    }

    /// Only reusable choices belong in defaults, never generated tracks,
    /// source language inferred from media, or the active project/track ID.
    static func saveTranslationDefaults(_ state: SubtitleTranslationProjectState,
                                        defaults: UserDefaults = .standard) {
        let value = TranslationDefaults(isEnabled: state.isEnabled, outputStyle: state.outputStyle,
            providerID: state.providerID, targetLanguageTags: state.targetLanguageTags)
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: translationDefaultsKey)
        }
    }

    static func loadTranslationDefaults(defaults: UserDefaults = .standard) -> SubtitleTranslationProjectState {
        var state = SubtitleTranslationProjectState.initial
        guard let data = defaults.data(forKey: translationDefaultsKey),
              let saved = try? JSONDecoder().decode(TranslationDefaults.self, from: data) else { return state }
        state.isEnabled = saved.isEnabled
        state.outputStyle = saved.outputStyle
        state.providerID = saved.providerID
        state.targetLanguageTags = Array(saved.targetLanguageTags.prefix(saved.outputStyle.maximumTargetCount))
        return state
    }

    static func resetTranslationDefaults(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: translationDefaultsKey)
        defaults.removeObject(forKey: translationProviderSelectionKey)
    }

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
