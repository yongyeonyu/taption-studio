import Foundation

enum PremiumFeature: String, CaseIterable, Sendable {
    case speakerSettings = "speaker_settings"
    case speechRecognition = "speech_recognition"
    case subtitleVideoExport = "subtitle_video_export"
    case videoWithSubtitlesExport = "video_with_subtitles_export"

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
        case .speakerSettings, .speechRecognition, .subtitleVideoExport, .videoWithSubtitlesExport:
            return state.removesAds
        }
    }
}
