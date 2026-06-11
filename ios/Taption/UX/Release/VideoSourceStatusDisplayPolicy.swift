import CoreGraphics
import Foundation

struct VideoSourceStatusDisplayContent: Equatable {
    let infoText: String?
    let sourceNameText: String
    let usesTruncatedSourceName: Bool
}

enum VideoSourceStatusDisplayPolicy {
    static let fullMetadataMinimumWidth: CGFloat = 168
    static let compactFilenameMinimumWidth: CGFloat = 136
    private static let mediumStemPrefixCount = 11
    private static let narrowStemPrefixCount = 9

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
        } else if width >= fullMetadataMinimumWidth {
            filenameText = trimmedName
            usesTruncatedSourceName = false
        } else if width >= compactFilenameMinimumWidth {
            filenameText = compactFilename(
                from: trimmedName,
                stemPrefixCount: mediumStemPrefixCount,
                includeExtension: true
            )
            usesTruncatedSourceName = filenameText != trimmedName
        } else {
            filenameText = compactFilename(
                from: trimmedName,
                stemPrefixCount: narrowStemPrefixCount,
                includeExtension: false
            )
            usesTruncatedSourceName = filenameText != trimmedName
        }

        return VideoSourceStatusDisplayContent(
            infoText: showInfo ? trimmedInfo : nil,
            sourceNameText: filenameText,
            usesTruncatedSourceName: usesTruncatedSourceName
        )
    }

    private static func compactFilename(
        from sourceName: String,
        stemPrefixCount: Int,
        includeExtension: Bool
    ) -> String {
        let sourceURL = URL(fileURLWithPath: sourceName)
        let fileExtension = sourceURL.pathExtension
        let stem = sourceURL.deletingPathExtension().lastPathComponent

        guard stem.count > stemPrefixCount else {
            return sourceName
        }

        let prefix = String(stem.prefix(stemPrefixCount))
        if includeExtension, !fileExtension.isEmpty {
            return "\(prefix)...\(fileExtension)"
        }
        return "\(prefix)..."
    }
}
