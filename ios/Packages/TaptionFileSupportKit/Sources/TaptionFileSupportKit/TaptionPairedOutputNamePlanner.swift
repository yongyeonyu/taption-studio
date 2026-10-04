import Foundation

/// Reserves two filenames with one shared collision suffix. Callers own I/O.
public enum TaptionPairedOutputNamePlanner {
    public struct Names: Equatable, Hashable, Sendable {
        public let first: String
        public let second: String
    }

    public static func reserve(
        stem: String,
        firstExtension: String,
        secondStemSuffix: String,
        secondExtension: String,
        unavailable: Set<String>
    ) -> Names {
        let cleanStem = sanitizedStem(stem)
        let firstExtension = sanitizedStem(firstExtension)
        let secondExtension = sanitizedStem(secondExtension)
        let secondStemSuffix = secondStemSuffix.isEmpty ? "" : sanitizedStem(secondStemSuffix)
        let occupied = Set(unavailable.map(normalizedFilename))
        var ordinal = 1
        while true {
            let suffix = ordinal == 1 ? "" : " (\(ordinal))"
            let names = Names(first: "\(cleanStem)\(suffix).\(firstExtension)",
                              second: "\(cleanStem)\(secondStemSuffix)\(suffix).\(secondExtension)")
            if !occupied.contains(normalizedFilename(names.first)),
               !occupied.contains(normalizedFilename(names.second)) { return names }
            ordinal += 1
        }
    }

    private static func sanitizedStem(_ stem: String) -> String {
        let invalidScalars = CharacterSet.controlCharacters
        let ignoredContent = invalidScalars.union(.whitespacesAndNewlines)
        guard stem.unicodeScalars.contains(where: {
            $0 != "/" && $0 != "\\" && !ignoredContent.contains($0)
        }) else { return "Untitled" }
        let sanitized = String(String.UnicodeScalarView(stem.unicodeScalars.map { scalar in
            if scalar == "/" || scalar == "\\" || invalidScalars.contains(scalar) { return "_" }
            return scalar
        })).trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty || sanitized == "." || sanitized == ".." ? "Untitled" : sanitized
    }

    private static func normalizedFilename(_ filename: String) -> String {
        filename.precomposedStringWithCanonicalMapping.lowercased()
    }
}
