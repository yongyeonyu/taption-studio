import AVFoundation
import Foundation

/// Output naming and sizing helpers shared by the overlay and burned subtitle
/// exports, so both writers agree on file type, even render dimensions and the
/// sanitized output stem.
nonisolated enum SubtitleExportFileNaming {
    /// AV1 WebM is handled by `AV1WebMExportCoordinator` before either
    /// AVAssetWriter path, so `.webmAV1` only keeps this switch exhaustive.
    static func fileType(
        for format: EditorInterfaceSettings.VideoExportFormat
    ) -> AVFileType {
        switch format {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        case .webmAV1:
            return .mov
        }
    }

    static func even(_ value: Int) -> Int {
        value.isMultiple(of: 2) ? value : value + 1
    }

    static func sanitizedStem(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "subtitle_video" }
        let invalidCharacters = CharacterSet(charactersIn: "\\/:*?\"<>|")
        let parts = trimmed.components(separatedBy: invalidCharacters)
        let joined = parts.joined(separator: "_")
        return joined.isEmpty ? "subtitle_video" : joined
    }
}
