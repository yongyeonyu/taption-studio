import Foundation

struct SubtitleAutosaveRecoveryPromptState: Equatable, Sendable {
    let sourceDisplayName: String
    let savedAtDisplayText: String
    let subtitleCount: Int
    let changedSegmentCount: Int

    var accessibilityValue: String {
        "\(sourceDisplayName) saved \(savedAtDisplayText) subtitles \(subtitleCount) changed \(changedSegmentCount)"
    }
}
