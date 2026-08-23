import Foundation
import TaptionSubtitlePolicy

/// App-side bridge between the shipped policy registry and the user-scoped
/// subtitle-learning overlay. The shipped registry remains the source of truth
/// for built-in availability; custom policy files never claim a built-in that
/// is absent from that registry.
nonisolated enum SubtitleLearningRuntime {
    private static let bundledPolicy = try? LanguagePolicyBundle.bundled()

    static var shippedLanguages: [String] {
        bundledPolicy.map { $0.registry.languageProfiles.keys.sorted() } ?? []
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

    /// Packaging policy used by the editor linter. Resolution follows the
    /// exact custom -> shipped language profile -> generic fallback contract;
    /// a custom with a missing/stale parity receipt cannot reach this path.
    static func resolvedLintPolicy(for language: String, directory: URL) -> FittedPackagingPolicy? {
        guard let bundle = bundledPolicy else { return nil }
        let normalized = language.lowercased()
        let store = CustomSubtitlePolicyStore(directory: directory)
        let builtin = builtinAvailability(for: normalized)
        let availability = store.availability(
            language: normalized,
            builtinLoraPresent: builtin.lora,
            builtinDLPresent: builtin.dl
        )
        switch LanguagePolicyResolver.resolve(.lora, availability: availability) {
        case .custom:
            return store.load(language: normalized).lora?.packaging
        case .builtin:
            guard let pair = bundle.registry.languageProfiles[normalized],
                  let loraPolicyID = pair.loraPolicyID,
                  let packaging = bundle.loraProfiles[loraPolicyID]?.packaging else {
                return Self.fittedPackaging(from: bundle.generic.packaging)
            }
            return Self.fittedPackaging(from: packaging)
        case .generic:
            return Self.fittedPackaging(from: bundle.generic.packaging)
        }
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
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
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
