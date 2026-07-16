import Foundation

nonisolated struct WhisperRecognitionLanguagePinResolution: Equatable, Sendable {
    /// The locale identifier to hand WhisperKit (a canonical catalog id).
    let localeIdentifier: String
    /// True when the user explicitly chose the language; false when it was
    /// derived from the device locale or the historical default.
    let isPinned: Bool
}

/// R4 — language fixing hint. WhisperKit auto-detection can misfire (a Korean
/// clip transcribed as Japanese, etc.). The recognition path always passes an
/// explicit `language`, so the real job is choosing *which* one:
///   1. an explicit project language setting pins the language (no auto-detect);
///   2. otherwise ("Automatic") prefer the device language, so a non-Korean user
///      who never touched the setting isn't silently forced to Korean;
///   3. only if neither is a recognized language, fall back to the historical
///      default.
///
/// Pure and deterministic. The resolved id is inherited by any downstream queue
/// (e.g. Batch Studio) so every queued item pins the same language.
nonisolated enum WhisperRecognitionLanguagePinPolicy {
    /// Historical default, kept as the last resort so behavior for an
    /// unrecognized device locale is unchanged.
    static let fallbackLocaleIdentifier = "ko-KR"

    static func resolve(
        projectLocaleIdentifier: String?,
        systemLocaleIdentifier: String?,
        fallbackLocaleIdentifier: String = fallbackLocaleIdentifier
    ) -> WhisperRecognitionLanguagePinResolution {
        if let pinned = VoiceInputLocaleCatalog.canonicalIdentifier(for: projectLocaleIdentifier) {
            return WhisperRecognitionLanguagePinResolution(localeIdentifier: pinned, isPinned: true)
        }
        if let system = VoiceInputLocaleCatalog.canonicalIdentifier(for: systemLocaleIdentifier) {
            return WhisperRecognitionLanguagePinResolution(localeIdentifier: system, isPinned: false)
        }
        return WhisperRecognitionLanguagePinResolution(
            localeIdentifier: fallbackLocaleIdentifier,
            isPinned: false
        )
    }
}
