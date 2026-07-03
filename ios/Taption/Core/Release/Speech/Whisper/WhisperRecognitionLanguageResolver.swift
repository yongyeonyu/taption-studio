import Foundation

nonisolated struct WhisperRecognitionLanguageResolution: Equatable, Sendable {
    let requestedLocaleIdentifier: String?
    let resolvedLocaleIdentifier: String
    let source: String
}

nonisolated enum WhisperRecognitionLanguageResolver {
    private static let majorLanguageRepresentatives = [
        "ko": "ko-KR",
        "en": "en-US",
        "ja": "ja-JP",
        "zh": "zh-CN"
    ]

    static func resolve(
        requestedLocaleIdentifier: String?,
        systemLocaleIdentifier: String = Locale.current.identifier
    ) -> WhisperRecognitionLanguageResolution {
        if let requested = normalizedRepresentative(for: requestedLocaleIdentifier) {
            return WhisperRecognitionLanguageResolution(
                requestedLocaleIdentifier: requestedLocaleIdentifier,
                resolvedLocaleIdentifier: requested,
                source: "requested"
            )
        }
        if let system = normalizedRepresentative(for: systemLocaleIdentifier) {
            return WhisperRecognitionLanguageResolution(
                requestedLocaleIdentifier: requestedLocaleIdentifier,
                resolvedLocaleIdentifier: system,
                source: "system"
            )
        }
        return WhisperRecognitionLanguageResolution(
            requestedLocaleIdentifier: requestedLocaleIdentifier,
            resolvedLocaleIdentifier: "en-US",
            source: "fallback"
        )
    }

    private static func normalizedRepresentative(for localeIdentifier: String?) -> String? {
        guard let localeIdentifier else { return nil }
        let trimmed = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let major = trimmed.split(separator: "-").first.map(String.init)?.lowercased()
        return major.flatMap { majorLanguageRepresentatives[$0] }
    }
}
