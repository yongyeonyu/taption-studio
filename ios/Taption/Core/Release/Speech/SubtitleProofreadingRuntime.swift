import Foundation
import NaturalLanguage
#if canImport(FoundationModels)
import FoundationModels
import TaptionSubtitlePolicy
#endif

nonisolated enum SubtitleProofreadingSentenceAvailability: Equatable, Sendable {
    case loading
    case available
    case languageUnavailable
    case unavailable
    case failed
}

nonisolated enum SubtitleProofreadingFindingSource: String, Equatable, Hashable, Sendable {
    case deterministicRule = "deterministic_rule"
    case textChecker = "text_checker"
    case appleFoundationModels = "apple_foundation_models"
    case localLLM = "local_llm"
}

nonisolated struct SubtitleProofreadingScanCue: Equatable, Sendable {
    let segmentID: UUID
    let text: String
}

nonisolated struct SubtitleProofreadingWordCandidate: Equatable, Sendable {
    let segmentID: UUID
    let sourceText: String
    let language: String?
    let wordRange: NSRange
    let originalWord: String
    let suggestions: [String]
    let sources: [SubtitleProofreadingFindingSource]
    /// A whole-line proposal instead of word suggestions (`QWNOPN1208`).
    var lineProposal: String? = nil
}

private nonisolated struct SubtitleProofreadingAnalyzedCue: Sendable {
    let cue: SubtitleProofreadingScanCue
    let language: String?
    let wordRanges: [NSRange]
}

nonisolated enum SubtitleProofreadingRuntime {
    static let scanBatchSize = 64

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

    static func scanWordCandidates(
        in cues: [SubtitleProofreadingScanCue]
    ) async -> [SubtitleProofreadingWordCandidate] {
        let analyzed = cues.compactMap { cue -> SubtitleProofreadingAnalyzedCue? in
            guard !cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            let ranges = SubtitleProofreadingPolicy.wordRanges(in: cue.text)
            guard !ranges.isEmpty else { return nil }
            return SubtitleProofreadingAnalyzedCue(
                cue: cue,
                language: language(for: cue.text),
                wordRanges: ranges
            )
        }
        guard !analyzed.isEmpty, !Task.isCancelled else { return [] }

        var cueIndexesByLanguage: [String: [Int]] = [:]
        for index in analyzed.indices {
            cueIndexesByLanguage[analyzed[index].language ?? "", default: []]
                .append(index)
        }
        var suspectedWordsByCueIndex: [Int: Set<String>] = [:]
        for languageKey in cueIndexesByLanguage.keys.sorted() {
            guard let cueIndexes = cueIndexesByLanguage[languageKey] else { continue }
            var offset = 0
            while offset < cueIndexes.count, !Task.isCancelled {
                let upperBound = min(offset + scanBatchSize, cueIndexes.count)
                let batchIndexes = Array(cueIndexes[offset..<upperBound])
                let scanned = await SpellCheckStage.suspectedWords(
                    inBatch: batchIndexes.map { analyzed[$0].cue.text },
                    language: languageKey.isEmpty ? nil : languageKey
                )
                for (resultOffset, words) in scanned.enumerated()
                where resultOffset < batchIndexes.count && !words.isEmpty {
                    suspectedWordsByCueIndex[batchIndexes[resultOffset]] = Set(
                        words.map { $0.lowercased() }
                    )
                }
                offset = upperBound
                await Task.yield()
            }
        }
        guard !Task.isCancelled else { return [] }

        let suspectedWords = suspectedWordsByCueIndex
        var results: [SubtitleProofreadingWordCandidate] = []
        var offset = 0
        while offset < analyzed.count, !Task.isCancelled {
            let upperBound = min(offset + scanBatchSize, analyzed.count)
            let batchRange = offset..<upperBound
            let batchResults = await MainActor.run {
                var candidates: [SubtitleProofreadingWordCandidate] = []
                for cueIndex in batchRange {
                    let item = analyzed[cueIndex]
                    let source = item.cue.text as NSString
                    let suspectedWordsForCue = suspectedWords[cueIndex] ?? []
                    for wordRange in item.wordRanges {
                        guard NSMaxRange(wordRange) <= source.length else { continue }
                        let word = source.substring(with: wordRange)
                        let deterministic = SubtitleProofreadingPolicy
                            .deterministicWordSuggestions(for: word)
                        let checker = suspectedWordsForCue.contains(word.lowercased())
                            ? SpellCheckStage.guesses(
                                forWordRange: wordRange,
                                in: item.cue.text,
                                language: item.language
                            )
                            : []
                        var seen: Set<String> = []
                        let suggestions = (deterministic + checker).filter {
                            !$0.isEmpty && $0 != word && seen.insert($0).inserted
                        }
                        guard !suggestions.isEmpty else { continue }
                        var sources: [SubtitleProofreadingFindingSource] = []
                        if !deterministic.isEmpty {
                            sources.append(.deterministicRule)
                        }
                        if !checker.isEmpty {
                            sources.append(.textChecker)
                        }
                        candidates.append(
                            SubtitleProofreadingWordCandidate(
                                segmentID: item.cue.segmentID,
                                sourceText: item.cue.text,
                                language: item.language,
                                wordRange: wordRange,
                                originalWord: word,
                                suggestions: suggestions,
                                sources: sources
                            )
                        )
                    }
                }
                return candidates
            }
            results.append(contentsOf: batchResults)
            offset = upperBound
            await Task.yield()
        }
        return Task.isCancelled ? [] : results
    }
}
