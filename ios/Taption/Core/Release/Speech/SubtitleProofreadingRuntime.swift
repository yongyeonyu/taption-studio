import Foundation
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
#endif

nonisolated enum SubtitleProofreadingSentenceAvailability: Equatable, Sendable {
    case loading
    case available
    case languageUnavailable
    case unavailable
    case failed
}

nonisolated enum SubtitleProofreadingRuntime {
    static func language(for text: String) -> String? {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage?.rawValue
    }

    @MainActor
    static func wordSuggestions(
        text: String,
        range: NSRange,
        language: String?
    ) -> [String] {
        guard SubtitleProofreadingPolicy.wordRange(
            validating: range,
            in: text
        ) != nil else {
            return []
        }
        let word = (text as NSString).substring(with: range)
        let candidates = SubtitleProofreadingPolicy
            .deterministicWordSuggestions(for: word)
            + SpellCheckStage.guesses(
                forWordRange: range,
                in: text,
                language: language
            )
        var seen: Set<String> = []
        return candidates.filter {
            !$0.isEmpty && $0 != word && seen.insert($0).inserted
        }
    }

    static func sentenceSuggestions(
        for text: String,
        language: String?
    ) async -> (
        availability: SubtitleProofreadingSentenceAvailability,
        candidates: [String]
    ) {
        guard let language = language?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ),
        !language.isEmpty else {
            return (.languageUnavailable, [])
        }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            guard model.supportsLocale(Locale(identifier: language)) else {
                return (.languageUnavailable, [])
            }
            guard model.availability == .available else {
                return (.unavailable, [])
            }
            let session = LanguageModelSession(
                model: model,
                instructions: "Correct grammar in subtitle text. Preserve meaning, names, punctuation intent, and line breaks. Return only the corrected subtitle text."
            )
            do {
                let response = try await session.respond(
                    to: "Language: \(language)\nSubtitle:\n\(text)"
                )
                guard model.availability == .available else {
                    return (.unavailable, [])
                }
                let candidate = response.content.trimmingCharacters(
                    in: .whitespacesAndNewlines
                )
                guard !candidate.isEmpty,
                      candidate != text,
                      candidate.count <= max(text.count * 4, text.count + 80) else {
                    return (.available, [])
                }
                return (.available, [candidate])
            } catch {
                return model.availability == .available
                    ? (.failed, [])
                    : (.unavailable, [])
            }
        }
        #endif
        return (.unavailable, [])
    }
}
