import CoreGraphics
import Foundation

struct VideoSourceStatusDisplayContent: Equatable {
    let infoText: String?
    let sourceNameText: String
    let usesTruncatedSourceName: Bool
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
        let filenameText: String
        let usesTruncatedSourceName: Bool

        if trimmedName.isEmpty {
            filenameText = trimmedInfo
            usesTruncatedSourceName = false
        } else {
            filenameText = trimmedName
            usesTruncatedSourceName = false
        }

        return VideoSourceStatusDisplayContent(
            infoText: showInfo ? trimmedInfo : nil,
            sourceNameText: filenameText,
            usesTruncatedSourceName: usesTruncatedSourceName
        )
    }
}
