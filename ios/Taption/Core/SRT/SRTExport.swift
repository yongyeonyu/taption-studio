import Foundation

enum SRTExport {
    nonisolated static func defaultFilename(for sourceURL: URL?) -> String {
        if let sourceURL {
            let filename = sourceURL.lastPathComponent
            if !filename.isEmpty {
                return filename
            }
        }
        return "edited_subtitles.srt"
    }

    nonisolated static func nextSaveAsFilename(for sourceURL: URL?) -> String {
        let fallbackStem = "edited_subtitles"
        let extensionName = normalizedExtension(for: sourceURL)
        let sourceStem = sourceURL?.deletingPathExtension().lastPathComponent ?? fallbackStem
        let (baseStem, preferredStartIndex) = normalizedSaveAsStem(from: sourceStem)
        let directoryURL = sourceURL?.deletingLastPathComponent()
        var index = preferredStartIndex

        while let directoryURL {
            let candidateURL = directoryURL.appending(path: numberedFilename(stem: baseStem, index: index, pathExtension: extensionName))
            if !FileManager.default.fileExists(atPath: candidateURL.path) {
                break
            }
            index += 1
        }

        return numberedFilename(stem: baseStem, index: index, pathExtension: extensionName)
    }

    nonisolated static func contents(
        for segments: [SubtitleSegment],
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil
    ) -> String {
        SRTFormatter.format(
            segments,
            speakerColorMode: speakerColorMode,
            styleSettings: styleSettings
        )
    }

    private nonisolated static func normalizedExtension(for sourceURL: URL?) -> String {
        if let pathExtension = sourceURL?.pathExtension.trimmingCharacters(in: .whitespacesAndNewlines),
           !pathExtension.isEmpty {
            return pathExtension
        }
        return "srt"
    }

    private nonisolated static func normalizedSaveAsStem(from sourceStem: String) -> (base: String, nextIndex: Int) {
        let fallbackStem = "edited_subtitles"
        let trimmed = sourceStem.trimmingCharacters(in: .whitespacesAndNewlines)
        let stem = trimmed.isEmpty ? fallbackStem : trimmed
        guard let underscoreIndex = stem.lastIndex(of: "_") else {
            return (stem, 0)
        }
        let suffixStart = stem.index(after: underscoreIndex)
        let suffix = stem[suffixStart...]
        guard !suffix.isEmpty,
              suffix.allSatisfy(\.isNumber),
              let currentIndex = Int(suffix) else {
            return (stem, 0)
        }

        let base = String(stem[..<underscoreIndex])
        return (base.isEmpty ? fallbackStem : base, currentIndex + 1)
    }

    private nonisolated static func numberedFilename(
        stem: String,
        index: Int,
        pathExtension: String
    ) -> String {
        let suffix = String(format: "%02d", max(0, index))
        return "\(stem)_\(suffix).\(pathExtension)"
    }
}
