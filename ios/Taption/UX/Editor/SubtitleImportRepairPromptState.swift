import Foundation

struct SubtitleImportRepairPromptState: Equatable, Sendable {
    let overlappingSegmentCount: Int

    var accessibilityValue: String {
        "overlap \(overlappingSegmentCount)"
    }
}
