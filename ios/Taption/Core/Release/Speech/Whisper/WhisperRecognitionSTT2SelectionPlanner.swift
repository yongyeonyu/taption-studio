import TaptionSpeechPolicy

typealias WhisperRecognitionSTT2RegionalCatalog = TaptionSpeechPolicy
    .PackagedWhisperRecognitionSTT2RegionalCatalog

nonisolated enum WhisperRecognitionSTT2SelectionPlanner {
    typealias Plan = TaptionSpeechPolicy
        .PackagedWhisperRecognitionSTT2SelectionPlanner.Plan

    static func plan(
        appLanguageCode: String,
        catalog: WhisperRecognitionSTT2RegionalCatalog
    ) -> Plan {
        TaptionSpeechPolicy.PackagedWhisperRecognitionSTT2SelectionPlanner.plan(
            appLanguageCode: appLanguageCode,
            catalog: catalog
        )
    }
}
