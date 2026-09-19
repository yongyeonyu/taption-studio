import Foundation
import TaptionFileSupportKit
import TaptionSubtitleLearningKit
import TaptionSubtitlePolicy

nonisolated struct SubtitleLintPolicyResult: Equatable, Sendable {
    let policy: FittedPackagingPolicy
    let loraPolicyID: String
    let dlPolicyID: String
    let loraMaxCPS: Double
    let dlMaxCPS: Double

    var effectiveMaxCPS: Double {
        min(loraMaxCPS, dlMaxCPS)
    }
}

/// App-side bridge between the shipped policy registry and the user-scoped
/// subtitle-learning overlay. The shipped registry remains the source of truth
/// for built-in availability; custom policy files never claim a built-in that
/// is absent from that registry.
nonisolated enum SubtitleLearningRuntime {
    nonisolated struct AdmittedLanguageOption: Identifiable, Equatable, Sendable {
        let tag: String
        let key: String
        let displayName: String

        var id: String { tag }
    }

    /// Authored language admission catalog. The persisted policy boundary uses
    /// ISO 639-3 keys, while the UI admits stable BCP-47 tags and resolves them
    /// once before saving. This list is deliberately finite and reviewable.
    static let admittedLanguageTags = [
        "en", "ko-KR", "ja-JP", "zh-Hans", "es-ES", "fr-FR", "de-DE", "pt-BR", "hi-IN"
    ]

    private static let bundledPolicy = try? LanguagePolicyBundle.bundled()

    static var shippedLanguages: [String] {
        bundledPolicy.map { $0.registry.languageProfiles.keys.sorted() } ?? []
    }

    static var admittedLanguageOptions: [AdmittedLanguageOption] {
        admittedLanguageTags.compactMap { tag in
            let key = languageKey(for: tag)
            guard key != "und" else { return nil }
            let displayName = Locale.current.localizedString(forLanguageCode: tag)
                ?? Locale.current.localizedString(forLanguageCode: key)
                ?? tag
            return AdmittedLanguageOption(tag: tag, key: key, displayName: displayName)
        }
    }

    static func isAdmittedLanguage(_ languageTag: String) -> Bool {
        let key = languageKey(for: languageTag)
        return key != "und"
            && admittedLanguageOptions.contains(where: { $0.key == key })
    }

    static func languageKey(for languageTag: String?) -> String {
        if let key = bundledPolicy?.normalizedLanguageKey(languageTag) {
            return key
        }
        let normalized = (languageTag ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "_", with: "-")
        let base = normalized.split(separator: "-", maxSplits: 1).first.map(String.init) ?? ""
        switch base {
        case "ko", "kor": return "kor"
        case "ja", "jpn": return "jpn"
        case "en", "eng": return "eng"
        case "zh", "zho", "chi": return "zho"
        case "es", "spa": return "spa"
        case "fr", "fra", "fre": return "fra"
        case "de", "deu", "ger": return "deu"
        case "pt", "por": return "por"
        case "hi", "hin": return "hin"
        default: return base.count == 3 ? base : "und"
        }
    }

    static func builtinAvailability(for language: String) -> (lora: Bool, dl: Bool) {
        guard let bundle = bundledPolicy,
              let pair = bundle.registry.languageProfiles[language.lowercased()] else {
            return (false, false)
        }
        return (
            pair.loraPolicyID.flatMap { bundle.loraProfiles[$0] } != nil,
            pair.dlPolicyID.flatMap { bundle.dlProfiles[$0] } != nil
        )
    }

    /// Packaging and timing limits used by the editor linter. LoRA and DL
    /// resolve independently through custom -> shipped language -> generic;
    /// the stricter CPS cap is the one carried into the finding contract.
    static func resolvedLintPolicyResult(
        for language: String,
        directory: URL
    ) -> SubtitleLintPolicyResult? {
        guard let bundle = bundledPolicy else { return nil }
        let normalized = language.lowercased()
        let store = CustomSubtitlePolicyStore(directory: directory)
        let custom = store.load(language: normalized)
        let builtin = builtinAvailability(for: normalized)
        let availability = store.availability(
            language: normalized,
            builtinLoraPresent: builtin.lora,
            builtinDLPresent: builtin.dl
        )
        let loraSource = LanguagePolicyResolver.resolve(.lora, availability: availability)
        let dlSource = LanguagePolicyResolver.resolve(.dl, availability: availability)
        let packaging: FittedPackagingPolicy
        switch loraSource {
        case .custom:
            guard let customPackaging = custom.lora?.packaging else { return nil }
            packaging = customPackaging
        case .builtin:
            let source = bundle.registry.languageProfiles[normalized]?.loraPolicyID
                .flatMap { bundle.loraProfiles[$0]?.packaging }
                ?? bundle.generic.packaging
            packaging = Self.fittedPackaging(from: source)
        case .generic:
            packaging = Self.fittedPackaging(from: bundle.generic.packaging)
        }

        let dlMaxCPS: Double
        switch dlSource {
        case .custom:
            guard let timing = custom.dl?.timing else { return nil }
            dlMaxCPS = timing.maxCPS
        case .builtin:
            dlMaxCPS = bundle.registry.languageProfiles[normalized]?.dlPolicyID
                .flatMap { bundle.dlProfiles[$0]?.timing.maxCPS }
                ?? bundle.generic.timing.maxCPS
        case .generic:
            dlMaxCPS = bundle.generic.timing.maxCPS
        }

        let loraMaxCPS = packaging.maxCPS
        let effectiveMaxCPS = min(loraMaxCPS, dlMaxCPS)
        return SubtitleLintPolicyResult(
            policy: Self.fittedPackaging(from: packaging, maxCPS: effectiveMaxCPS),
            loraPolicyID: LanguagePolicyResolver.resolvedPolicyID(
                .lora,
                availability: availability
            ),
            dlPolicyID: LanguagePolicyResolver.resolvedPolicyID(
                .dl,
                availability: availability
            ),
            loraMaxCPS: loraMaxCPS,
            dlMaxCPS: dlMaxCPS
        )
    }

    static func resolvedLintPolicy(
        for language: String,
        directory: URL
    ) -> FittedPackagingPolicy? {
        resolvedLintPolicyResult(for: language, directory: directory)?.policy
    }

    private static func fittedPackaging(
        from source: LanguagePackagingPolicy
    ) -> FittedPackagingPolicy {
        FittedPackagingPolicy(
            targetCompactCharsMin: source.targetCompactCharsMin,
            targetCompactCharsMax: source.targetCompactCharsMax,
            hardMaxCompactChars: source.hardMaxCompactChars,
            minDurationSec: source.minDurationSec,
            hardMaxDurationSec: source.hardMaxDurationSec,
            maxCPS: source.maxCPS,
            maxDisplayLines: source.maxDisplayLines,
            orphanLineMaxChars: source.orphanLineMaxChars,
            wordGapBreakSec: source.wordGapBreakSec,
            sampleCount: 0
        )
    }

    private static func fittedPackaging(
        from source: FittedPackagingPolicy,
        maxCPS: Double
    ) -> FittedPackagingPolicy {
        FittedPackagingPolicy(
            targetCompactCharsMin: source.targetCompactCharsMin,
            targetCompactCharsMax: source.targetCompactCharsMax,
            hardMaxCompactChars: source.hardMaxCompactChars,
            minDurationSec: source.minDurationSec,
            hardMaxDurationSec: source.hardMaxDurationSec,
            maxCPS: maxCPS,
            maxDisplayLines: source.maxDisplayLines,
            orphanLineMaxChars: source.orphanLineMaxChars,
            wordGapBreakSec: source.wordGapBreakSec,
            sampleCount: source.sampleCount
        )
    }
}

nonisolated struct SubtitleLearningPreferences {
    private static let autoApplyKey = "taption.subtitle_learning.word_correction.auto_apply_after_stt"

    static var autoApplyWordCorrectionsAfterRecognition: Bool {
        get { UserDefaults.standard.bool(forKey: autoApplyKey) }
        set { UserDefaults.standard.set(newValue, forKey: autoApplyKey) }
    }
}

/// Small persistent wrapper around the pure suggestion accumulator. Recording
/// is bounded to D1's local replacement seam; bulk STT/ripple publishes decline
/// and therefore cannot turn imported text into accidental correction rules.
nonisolated struct CorrectionSuggestionStore: Sendable {
    private let fileURL: URL

    init(directory: URL) {
        fileURL = directory.appendingPathComponent("correction-suggestions-v1.json")
    }

    func load() -> CorrectionSuggestionAccumulator {
        guard let data = try? Data(contentsOf: fileURL),
              let value = try? JSONDecoder().decode(CorrectionSuggestionAccumulator.self, from: data) else {
            return CorrectionSuggestionAccumulator()
        }
        return value
    }

    func save(_ value: CorrectionSuggestionAccumulator) {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = TaptionJSONFileStore.makeEncoder(.compactSorted)
            try encoder.encode(value).write(to: fileURL, options: [.atomic])
        } catch {
            // Suggestions are advisory. A persistence failure must never block
            // an edit or alter the canonical subtitle document.
        }
    }
}

actor CorrectionSuggestionPersistence {
    static let shared = CorrectionSuggestionPersistence()

    func record(
        substitutions: [(before: String, after: String)],
        directory: URL
    ) {
        guard !substitutions.isEmpty else { return }
        let store = CorrectionSuggestionStore(directory: directory)
        var accumulator = store.load()
        for substitution in substitutions {
            accumulator.record(before: substitution.before, after: substitution.after)
        }
        store.save(accumulator)
    }

    func suggestions(
        existingNote: WordCorrectionNote,
        language: String?,
        directory: URL
    ) -> [WordCorrectionRule] {
        CorrectionSuggestionStore(directory: directory).load().suggestions(
            existingNote: existingNote,
            language: language
        )
    }

    @discardableResult
    func dismiss(
        from: String,
        to: String,
        existingNote: WordCorrectionNote,
        language: String?,
        directory: URL
    ) -> [WordCorrectionRule] {
        let store = CorrectionSuggestionStore(directory: directory)
        var accumulator = store.load()
        accumulator.dismiss(from: from, to: to)
        store.save(accumulator)
        return accumulator.suggestions(existingNote: existingNote, language: language)
    }
}
