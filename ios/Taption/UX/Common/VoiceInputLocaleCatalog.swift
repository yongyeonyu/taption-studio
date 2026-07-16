import Foundation

nonisolated struct VoiceInputLocaleOption: Identifiable, Hashable, Sendable {
    let id: String
    let label: String
}

nonisolated enum VoiceInputLocaleCatalog {
    static let majorOptions: [VoiceInputLocaleOption] = [
        VoiceInputLocaleOption(id: "ko-KR", label: "Korean"),
        VoiceInputLocaleOption(id: "en-US", label: "English"),
        VoiceInputLocaleOption(id: "ja-JP", label: "Japanese"),
        VoiceInputLocaleOption(id: "es-ES", label: "Spanish"),
        VoiceInputLocaleOption(id: "fr-FR", label: "French"),
        VoiceInputLocaleOption(id: "de-DE", label: "German"),
        VoiceInputLocaleOption(id: "pt-BR", label: "Portuguese"),
        VoiceInputLocaleOption(id: "hi-IN", label: "Hindi"),
        VoiceInputLocaleOption(id: "zh-CN", label: "Chinese")
    ]

    private static let canonicalIdentifierByPrimaryLanguage = [
        "en": "en-US",
        "ko": "ko-KR",
        "ja": "ja-JP",
        "zh": "zh-CN",
        "cmn": "zh-CN",
        "es": "es-ES",
        "fr": "fr-FR",
        "de": "de-DE",
        "pt": "pt-BR",
        "hi": "hi-IN"
    ]

    static func canonicalIdentifier(for localeIdentifier: String?) -> String? {
        guard let localeIdentifier else { return nil }
        let trimmed = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let normalized = trimmed
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        let primaryLanguage = normalized
            .split(separator: "-")
            .first
            .map(String.init) ?? normalized
        return canonicalIdentifierByPrimaryLanguage[primaryLanguage]
    }
}
