import CoreGraphics
import Foundation

struct VideoSourceStatusDisplayContent: Equatable {
    let infoText: String?
    let sourceNameText: String
}

enum VideoSourceStatusDisplayPolicy {
    static let fullMetadataMinimumWidth: CGFloat = 168

    static func content(
        infoText: String,
        sourceName: String,
        availableWidth: CGFloat
    ) -> VideoSourceStatusDisplayContent {
        let trimmedInfo = infoText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = sourceName.trimmingCharacters(in: .whitespacesAndNewlines)
        let width = max(0, availableWidth)
        let showInfo = width >= fullMetadataMinimumWidth && !trimmedInfo.isEmpty

        return VideoSourceStatusDisplayContent(
            infoText: showInfo ? trimmedInfo : nil,
            sourceNameText: trimmedName.isEmpty ? trimmedInfo : trimmedName
        )
    }
}
