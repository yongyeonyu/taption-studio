import Foundation

nonisolated struct WhisperRecognitionLanguagePinResolution: Equatable, Sendable {
    /// Canonical device hint or explicit project locale used for UI/provenance.
    let localeIdentifier: String
    /// Non-nil only for an explicit project-language selection. Automatic must
    /// let Whisper inspect the spoken audio instead of pinning the iPad locale.
    let decoderLanguageCode: String?
    /// True when the user explicitly chose the language; false when it was
    /// derived from the device locale or the historical default.
    let isPinned: Bool
}

/// R4 — language selection. An explicit project choice remains a hard decoder
/// pin. Automatic keeps the iPad language only as a UI/provenance hint and lets
/// Whisper detect the language spoken in the audio:
///   1. an explicit project language setting pins the language (no auto-detect);
///   2. otherwise ("Automatic") no decoder language is supplied;
///   3. only if neither is a recognized language, fall back to the historical
///      UI hint. The fallback is never a decoder pin.
///
/// Pure and deterministic. The resolved id is inherited by any downstream queue
/// (e.g. Batch Studio) so every queued item pins the same language.
nonisolated enum WhisperRecognitionLanguagePinPolicy {
    /// Historical default, kept as the last resort so behavior for an
    /// unrecognized device locale is unchanged.
    static let fallbackLocaleIdentifier = "ko-KR"

    /// `Locale.current` follows the device region and can stay `ko_KR` even
    /// after the user changes the iPad's primary language to English. Speech
    /// recognition's Automatic setting follows that primary language instead.
    static func deviceLocaleIdentifier(
        preferredLanguageIdentifiers: [String],
        currentLocaleIdentifier: String?
    ) -> String? {
        preferredLanguageIdentifiers.first(where: {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) ?? currentLocaleIdentifier
    }

    static func resolve(
        projectLocaleIdentifier: String?,
        systemLocaleIdentifier: String?,
        fallbackLocaleIdentifier: String = fallbackLocaleIdentifier
    ) -> WhisperRecognitionLanguagePinResolution {
        if let pinned = VoiceInputLocaleCatalog.canonicalIdentifier(for: projectLocaleIdentifier) {
            return WhisperRecognitionLanguagePinResolution(
                localeIdentifier: pinned,
                decoderLanguageCode: pinned.split(separator: "-").first.map(String.init),
                isPinned: true
            )
        }
        if let system = VoiceInputLocaleCatalog.canonicalIdentifier(for: systemLocaleIdentifier) {
            return WhisperRecognitionLanguagePinResolution(
                localeIdentifier: system,
                decoderLanguageCode: nil,
                isPinned: false
            )
        }
        return WhisperRecognitionLanguagePinResolution(
            localeIdentifier: fallbackLocaleIdentifier,
            decoderLanguageCode: nil,
            isPinned: false
        )
    }
}
