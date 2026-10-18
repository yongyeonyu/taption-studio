import Foundation

nonisolated struct WhisperRecognitionLanguageResolution: Equatable, Sendable {
    let requestedLocaleIdentifier: String?
    let resolvedLocaleIdentifier: String
    let source: String
}

/// Automatic recognition may use the device language as a decoder hint, but it
/// must not turn that hint into the learned-policy language. A detected speech
/// language wins before LoRA/DL eligibility is evaluated; an explicit project
/// language remains a hard pin.
nonisolated struct WhisperRecognitionEffectiveLanguageResolution: Equatable, Sendable {
    let requestedLocaleIdentifier: String?
    let hintLocaleIdentifier: String
    let detectedLocaleIdentifier: String?
    let effectiveLocaleIdentifier: String
    let source: String
    let isPinned: Bool
}

nonisolated enum WhisperRecognitionLanguageResolver {
    /// Detect from actual speech rather than an optional noise/silence prefix.
    /// Bound extraction to one decoder context; explicit languages bypass this.
    static func detectionRange(duration: Double, speechRanges: [RecognitionTimeRange]) -> RecognitionTimeRange? {
        guard duration.isFinite, duration > 0 else { return nil }
        let valid = speechRanges.filter {
            $0.start.isFinite && $0.end.isFinite && $0.end > $0.start && $0.start < duration && $0.end > 0
        }.sorted { $0.start < $1.start }
        // With no speech evidence the prefix may contain only music. Pinning
        // its detected language would force every later window into that
        // language. Keep the decoder's per-window automatic mode instead.
        guard let selected = valid.first(where: {
            min(duration, $0.end) - max(0, $0.start) >= 1.5
        }) ?? valid.first else { return nil }
        let start = max(0, selected.start)
        return RecognitionTimeRange(start: start, end: min(duration, start + 30))
    }

    /// Whisper's single-sample detection is not reliable enough to override the
    /// device language when the speech mixes languages (Korean narration with
    /// English product names is detected as English). Pinning the wrong code
    /// makes the decoder translate every window into it. Keep the detected
    /// language only when it is the hint, is near-certain, or the hint language
    /// is not a plausible alternative; otherwise pin the device language.
    static let confidentDetectionProbability = 0.95
    static let plausibleHintProbability = 0.03

    static func pinnableDetectedLanguage(
        detectedCode: String,
        probabilities: [String: Float],
        hintLocaleIdentifier: String
    ) -> String {
        guard let hintCode = hintLocaleIdentifier.split(separator: "-").first
            .map({ String($0).lowercased() }),
              normalizedRepresentative(for: hintCode) != nil,
              hintCode != detectedCode.lowercased() else { return detectedCode }
        func probability(_ code: String) -> Double {
            guard let raw = probabilities[code] else { return 0 }
            let value = Double(raw)
            return value <= 0 ? exp(value) : value
        }
        if probability(detectedCode) >= confidentDetectionProbability { return detectedCode }
        return probability(hintCode) >= plausibleHintProbability ? hintCode : detectedCode
    }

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

    static func effectiveLanguage(
        requestedLocaleIdentifier: String?,
        hintLocaleIdentifier: String,
        detectedLocaleIdentifier: String?,
        isPinned: Bool
    ) -> WhisperRecognitionEffectiveLanguageResolution {
        let hint = normalizedRepresentative(for: hintLocaleIdentifier) ?? "en-US"
        let requested = normalizedRepresentative(for: requestedLocaleIdentifier)
        let detected = detectedLanguageIdentifier(for: detectedLocaleIdentifier)
        let effective: String
        let source: String
        if isPinned, let requested {
            effective = requested
            source = "requested"
        } else if let detected {
            effective = detected
            source = "detected"
        } else {
            effective = hint
            source = "system_hint"
        }
        return WhisperRecognitionEffectiveLanguageResolution(
            requestedLocaleIdentifier: requestedLocaleIdentifier,
            hintLocaleIdentifier: hint,
            detectedLocaleIdentifier: detected,
            effectiveLocaleIdentifier: effective,
            source: source,
            isPinned: isPinned
        )
    }

    /// Small, deterministic fallback for engines that return text but no
    /// language metadata. It intentionally only promotes a script when the
    /// evidence is unambiguous; callers retain their device hint otherwise.
    static func detectSpeechLanguage(in text: String) -> String? {
        let scalars = text.unicodeScalars
        if scalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) {
            return "ko-KR"
        }
        if scalars.contains(where: {
            (0x3040...0x30FF).contains($0.value)
        }) {
            return "ja-JP"
        }
        if scalars.contains(where: {
            (0x3400...0x4DBF).contains($0.value)
                || (0x4E00...0x9FFF).contains($0.value)
        }) {
            return "zh-CN"
        }
        let hasLatinLetter = text.unicodeScalars.contains {
            ($0.value >= 0x41 && $0.value <= 0x5A)
                || ($0.value >= 0x61 && $0.value <= 0x7A)
        }
        return hasLatinLetter ? "en-US" : nil
    }

    /// Converts Whisper's ISO language code to a stable policy tag while
    /// retaining unsupported languages as their primary subtag. That keeps an
    /// unknown detected language distinct from a missing detection, so learned
    /// Korean artifacts cannot be enabled through the device-language hint.
    static func detectedLanguageIdentifier(for identifier: String?) -> String? {
        guard let identifier else { return nil }
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let representative = normalizedRepresentative(for: trimmed) {
            return representative
        }
        return trimmed
            .replacingOccurrences(of: "_", with: "-")
            .split(separator: "-")
            .first
            .map { String($0).lowercased() }
    }

    private static func normalizedRepresentative(for localeIdentifier: String?) -> String? {
        guard let localeIdentifier else { return nil }
        let trimmed = localeIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let major = trimmed.split(separator: "-").first.map(String.init)?.lowercased()
        return major.flatMap { majorLanguageRepresentatives[$0] }
    }
}
