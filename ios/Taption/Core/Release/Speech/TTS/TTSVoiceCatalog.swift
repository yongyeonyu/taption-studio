import Foundation

/// Where a synthesis voice comes from. Personal Voice (iOS 17+, user-trained) is
/// preferred; a built-in system voice is the always-available fallback so the
/// feature is *never blocked* — an untrained user still gets working dubbing,
/// just in a system voice, with an in-app "train in Settings" nudge.
public nonisolated enum TTSVoiceKind: String, Codable, Sendable, CaseIterable {
    case personal
    case system
}

/// Authorization state for Apple Personal Voice. Mirrors
/// `AVSpeechSynthesizer.PersonalVoiceAuthorizationStatus` but is framework-free
/// so the resolution policy stays pure/testable; the AV adapter maps into it.
public nonisolated enum TTSPersonalVoiceAuthorization: String, Codable, Sendable {
    case notDetermined
    case denied
    case unsupported
    case authorized
}

/// A resolvable voice, independent of AVFoundation. The AV adapter builds these
/// from `AVSpeechSynthesisVoice`; tests build them directly.
public nonisolated struct TTSVoiceDescriptor: Codable, Equatable, Sendable, Identifiable {
    /// AVSpeechSynthesisVoice identifier (stable per install).
    public let id: String
    public let kind: TTSVoiceKind
    public let name: String
    /// BCP-47 language tag as AVFoundation reports it, e.g. "ko-KR", "en-US".
    public let languageBCP47: String

    public init(id: String, kind: TTSVoiceKind, name: String, languageBCP47: String) {
        self.id = id
        self.kind = kind
        self.name = name
        self.languageBCP47 = languageBCP47
    }

    /// Primary subtag lowercased, e.g. "ko" for "ko-KR" — used for language
    /// matching that ignores region.
    public var languagePrimarySubtag: String {
        languageBCP47.split(separator: "-").first.map { $0.lowercased() } ?? languageBCP47.lowercased()
    }

    public var isPersonal: Bool { kind == .personal }
}

/// The outcome of resolving a voice for a language, plus *why* — the UI shows the
/// "train Personal Voice" nudge only when a personal voice was wanted but a
/// system voice had to stand in.
public nonisolated struct TTSVoiceResolution: Equatable, Sendable {
    public enum Fallback: String, Equatable, Sendable {
        /// A trained personal voice matched the language — no nudge.
        case none
        /// Personal Voice unavailable/unauthorized/untrained; using system voice.
        case personalUnavailable
        /// Requested a specific voice id that no longer exists; using best match.
        case requestedVoiceMissing
        /// No voice matched the language at all; using the platform default.
        case languageUnavailable
    }

    public let voice: TTSVoiceDescriptor?
    public let fallback: Fallback

    public init(voice: TTSVoiceDescriptor?, fallback: Fallback) {
        self.voice = voice
        self.fallback = fallback
    }

    /// True when the UI should surface the "train your Personal Voice" nudge.
    public var suggestsPersonalVoiceTraining: Bool { fallback == .personalUnavailable }
}

/// Pure voice-selection policy: given the installed voices, the Personal Voice
/// authorization state, a target language, and an optional preferred voice id,
/// choose the best voice with a well-defined fallback ladder. No AVFoundation.
public nonisolated struct TTSVoiceCatalog: Equatable, Sendable {
    public let voices: [TTSVoiceDescriptor]
    public let personalVoiceAuthorization: TTSPersonalVoiceAuthorization

    public init(
        voices: [TTSVoiceDescriptor],
        personalVoiceAuthorization: TTSPersonalVoiceAuthorization
    ) {
        self.voices = voices
        self.personalVoiceAuthorization = personalVoiceAuthorization
    }

    public var personalVoices: [TTSVoiceDescriptor] { voices.filter(\.isPersonal) }
    public var systemVoices: [TTSVoiceDescriptor] { voices.filter { $0.kind == .system } }

    /// True when at least one personal voice is trained AND we are authorized to
    /// use it. When false the UI should nudge the user to train / grant access.
    public var hasUsablePersonalVoice: Bool {
        personalVoiceAuthorization == .authorized && !personalVoices.isEmpty
    }

    /// Resolve the voice to use for `language` (BCP-47 or primary subtag).
    ///
    /// Fallback ladder:
    ///  1. `preferredVoiceID` if it exists (records `requestedVoiceMissing` if not).
    ///  2. a language-matched personal voice (only if authorized).
    ///  3. a language-matched system voice.
    ///  4. any personal voice / any system voice (records `languageUnavailable`).
    public func resolve(
        language: String?,
        preferredVoiceID: String? = nil
    ) -> TTSVoiceResolution {
        // 1. Explicit preferred voice wins when still installed.
        if let preferredVoiceID, !preferredVoiceID.isEmpty {
            if let match = voices.first(where: { $0.id == preferredVoiceID }) {
                // A stored personal-voice id is only honored while authorized.
                if match.isPersonal && !hasUsablePersonalVoice {
                    return resolveByLanguage(language, forcedFallback: .personalUnavailable)
                }
                return TTSVoiceResolution(voice: match, fallback: .none)
            }
            return resolveByLanguage(language, forcedFallback: .requestedVoiceMissing)
        }
        return resolveByLanguage(language, forcedFallback: nil)
    }

    private func resolveByLanguage(
        _ language: String?,
        forcedFallback: TTSVoiceResolution.Fallback?
    ) -> TTSVoiceResolution {
        let subtag = Self.primarySubtag(of: language)

        // 2. Personal voice for the language, only when usable.
        if hasUsablePersonalVoice,
           let personal = bestMatch(in: personalVoices, subtag: subtag) {
            return TTSVoiceResolution(voice: personal, fallback: forcedFallback ?? .none)
        }

        // 3. System voice for the language.
        if let system = bestMatch(in: systemVoices, subtag: subtag) {
            // If a personal voice was wanted but unusable, tell the UI to nudge.
            let fb: TTSVoiceResolution.Fallback
            if let forcedFallback { fb = forcedFallback }
            else if !personalVoices.isEmpty || personalVoiceAuthorization != .authorized {
                fb = personalVoiceUnavailableFallback()
            } else {
                fb = .none
            }
            return TTSVoiceResolution(voice: system, fallback: fb)
        }

        // 4. No language match — take any available voice.
        let anyVoice = systemVoices.first ?? voices.first
        return TTSVoiceResolution(
            voice: anyVoice,
            fallback: anyVoice == nil ? .languageUnavailable : (forcedFallback ?? .languageUnavailable)
        )
    }

    /// When no explicit fallback reason forces the message, prefer the
    /// training nudge only when Personal Voice could plausibly help.
    private func personalVoiceUnavailableFallback() -> TTSVoiceResolution.Fallback {
        switch personalVoiceAuthorization {
        case .unsupported:
            return .none // device can't do Personal Voice; no nudge.
        case .authorized, .notDetermined, .denied:
            // Authorized-but-untrained (or not-yet-granted): a system voice is
            // standing in for a personal one, so surface the training nudge.
            return .personalUnavailable
        }
    }

    private func bestMatch(in pool: [TTSVoiceDescriptor], subtag: String?) -> TTSVoiceDescriptor? {
        guard let subtag, !subtag.isEmpty else { return pool.first }
        return pool.first { $0.languagePrimarySubtag == subtag }
    }

    private static func primarySubtag(of language: String?) -> String? {
        guard let language, !language.isEmpty else { return nil }
        return language.split(separator: "-").first.map { $0.lowercased() } ?? language.lowercased()
    }
}
