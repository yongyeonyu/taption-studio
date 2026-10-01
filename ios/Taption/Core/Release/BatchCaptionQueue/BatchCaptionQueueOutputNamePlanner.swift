import Foundation

nonisolated struct BatchCaptionQueueOutputNames: Codable, Equatable, Hashable, Sendable {
    let srtFilename: String
    let movieFilename: String
}

nonisolated enum BatchCaptionQueueOutputNamePlanner {
    nonisolated static func reserve(
        stem: String,
        unavailable: Set<String>
    ) -> BatchCaptionQueueOutputNames {
        let cleanStem = sanitizedStem(stem)
        let occupied = Set(unavailable.map(normalizedFilename))

        var ordinal = 1
        while true {
            let numberedSuffix = ordinal == 1 ? "" : " (\(ordinal))"
            let names = BatchCaptionQueueOutputNames(
                srtFilename: "\(cleanStem)\(numberedSuffix).srt",
                movieFilename: "\(cleanStem)_자막\(numberedSuffix).mov"
            )
            if !occupied.contains(normalizedFilename(names.srtFilename)),
               !occupied.contains(normalizedFilename(names.movieFilename)) {
                return names
            }
            ordinal += 1
        }
    }

    nonisolated private static func sanitizedStem(_ stem: String) -> String {
        let invalidScalars = CharacterSet.controlCharacters
        let ignoredContent = invalidScalars.union(.whitespacesAndNewlines)
        guard stem.unicodeScalars.contains(where: {
            $0 != "/" && $0 != "\\" && !ignoredContent.contains($0)
        }) else { return "Untitled" }
        let sanitized = String(String.UnicodeScalarView(stem.unicodeScalars.map { scalar in
            if scalar == "/" || scalar == "\\" || invalidScalars.contains(scalar) {
                return "_".unicodeScalars.first!
            }
            return scalar
        }))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty || sanitized == "." || sanitized == ".." ? "Untitled" : sanitized
    }

    nonisolated private static func normalizedFilename(_ filename: String) -> String {
        filename.precomposedStringWithCanonicalMapping.lowercased()
    }
}
