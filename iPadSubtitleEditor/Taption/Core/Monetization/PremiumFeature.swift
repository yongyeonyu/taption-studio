import Foundation

enum PremiumFeature: String, CaseIterable, Sendable {
    case speakerSettings = "speaker_settings"
    case speechRecognition = "speech_recognition"
    case subtitleVideoExport = "subtitle_video_export"
    case videoWithSubtitlesExport = "video_with_subtitles_export"
    case finalCutProjectExport = "final_cut_project_export"
    case lumaTools = "luma_tools"
    case customFontImport = "custom_font_import"

    var symbolName: String {
        switch self {
        case .speakerSettings:
            return "person.crop.circle.badge.plus"
        case .speechRecognition:
            return "waveform.and.mic"
        case .subtitleVideoExport:
            return "film.stack"
        case .videoWithSubtitlesExport:
            return "film"
        case .finalCutProjectExport:
            return "square.and.arrow.up.on.square"
        case .lumaTools:
            return "square.stack.3d.up"
        case .customFontImport:
            return "textformat"
        }
    }

    var accessibilityIdentifier: String {
        "popup.premium.\(rawValue)"
    }
}

enum PremiumFeatureAccessPolicy {
    nonisolated static func isUnlocked(
        _ feature: PremiumFeature,
        state: MonetizationState
    ) -> Bool {
        switch feature {
        case .speakerSettings, .speechRecognition, .subtitleVideoExport, .videoWithSubtitlesExport, .finalCutProjectExport, .lumaTools, .customFontImport:
            return state.removesAds
        }
    }
}
