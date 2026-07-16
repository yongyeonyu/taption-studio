import Foundation

/// UserDefaults-backed toggles for the speaker-diarization feature (J2).
///
/// Mirrors `SubtitleLearningPreferences`: lightweight nonisolated computed
/// properties over `UserDefaults.standard`, read by the post-STT hook. Default
/// `false` so behavior is unchanged until the user opts in and the engine exists.
nonisolated enum SpeakerDiarizationPreferences {
    static let autoApplyKey = "taption.diarization.auto_apply_after_stt"
    static let selectedModelKey = "taption.diarization.selected_model_id"

    /// Whether diarization runs automatically after an Auto-Caption (STT) pass.
    nonisolated static var autoApplyAfterRecognition: Bool {
        get { UserDefaults.standard.bool(forKey: autoApplyKey) }
        set { UserDefaults.standard.set(newValue, forKey: autoApplyKey) }
    }

    /// The model the user selected for diarization (defaults to the sole catalog entry).
    nonisolated static var selectedModelID: DiarizationModelID {
        get {
            guard let raw = UserDefaults.standard.string(forKey: selectedModelKey),
                  let id = DiarizationModelID(rawValue: raw) else {
                return .fluidAudioCommunity1
            }
            return id
        }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: selectedModelKey) }
    }
}
