import Foundation

struct SubtitleSpeakerSavePromptState: Equatable, Sendable {
    let suggestedMode: SRTSpeakerColorMode
    let targetFilename: String

    var accessibilityValue: String {
        "\(targetFilename) suggested \(suggestedMode.rawValue)"
    }
}
