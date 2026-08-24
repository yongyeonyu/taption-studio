import Foundation

nonisolated struct TaptionFactoryDefaults: Codable, Sendable {
    static let schema = "taption.factory_defaults.v1"

    let schemaVersion: String
    let subtitleStyle: SubtitleStyleSettings
    let editorInterface: EditorInterfaceSettings
    let videoCanvasDisplay: VideoCanvasDisplaySettings
    let clipAnalysisPrecisionStep: Int
    let autoCutBoundaryDuringVADEnabled: Bool
    let subtitleAutoSnapToCutEnabled: Bool
    let autoCaptionAlignsCutsAndGapsOnStart: Bool
    let trackpadDetailSearchRate: Double
    let speakerDiarizationEngineID: String
    let clipTransitionDurationSeconds: Double
    let clipTransitionAudioDissolveEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case subtitleStyle = "subtitle_style"
        case editorInterface = "editor_interface"
        case videoCanvasDisplay = "video_canvas_display"
        case clipAnalysisPrecisionStep = "clip_analysis_precision_step"
        case autoCutBoundaryDuringVADEnabled = "auto_cut_boundary_during_vad_enabled"
        case subtitleAutoSnapToCutEnabled = "subtitle_auto_snap_to_cut_enabled"
        case autoCaptionAlignsCutsAndGapsOnStart = "auto_caption_aligns_cuts_and_gaps_on_start"
        case trackpadDetailSearchRate = "trackpad_detail_search_rate"
        case speakerDiarizationEngineID = "speaker_diarization_engine_id"
        case clipTransitionDurationSeconds = "clip_transition_duration_seconds"
        case clipTransitionAudioDissolveEnabled = "clip_transition_audio_dissolve_enabled"
    }

    static let current: TaptionFactoryDefaults = {
        guard let url = Bundle.main.url(forResource: "FactoryDefaults", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let value = try? JSONDecoder().decode(TaptionFactoryDefaults.self, from: data),
              value.schemaVersion == schema else {
            fatalError("FactoryDefaults.json is missing or invalid")
        }
        return value
    }()
}
