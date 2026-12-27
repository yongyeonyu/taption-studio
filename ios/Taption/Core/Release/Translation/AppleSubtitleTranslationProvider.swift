import Foundation
import NaturalLanguage
import Translation

nonisolated enum SubtitleTranslationLanguageAvailability: String, Codable, Sendable {
    case installed
    case downloadable
    case unsupported
}

nonisolated struct SubtitleTranslationLanguageCandidate: Equatable, Identifiable, Sendable {
    let languageTag: String
    let displayName: String
    let availability: SubtitleTranslationLanguageAvailability

    var id: String { languageTag }
}

nonisolated enum SubtitleSourceLanguageResolver {
    static func resolve(
        known: SubtitleSourceLanguageProvenance?,
        subtitles: [SubtitleSegment],
        appLanguageTag: String
    ) -> SubtitleSourceLanguageProvenance {
        if let known,
           !known.languageTag.trimmingCharacters(
               in: .whitespacesAndNewlines
           ).isEmpty {
            return known
        }
        let sample = subtitles.lazy
            .filter { !$0.isGap }
            .map(\.text)
            .joined(separator: "\n")
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        if let detected = recognizer.dominantLanguage?.rawValue,
           !detected.isEmpty {
            return SubtitleSourceLanguageProvenance(
                languageTag: detected,
                origin: .appleDetection
            )
        }
        return SubtitleSourceLanguageProvenance(
            languageTag: appLanguageTag,
            origin: .appLanguageFallback
        )
    }
}

@MainActor
enum AppleSubtitleTranslationProvider {
    static let maximumBatchSize = 32

    static func languageCandidates(
        sourceLanguageTag: String,
        displayLocaleIdentifier: String
    ) async -> [SubtitleTranslationLanguageCandidate] {
        let availability = LanguageAvailability()
        let source = Locale.Language(identifier: sourceLanguageTag)
        let displayLocale = Locale(identifier: displayLocaleIdentifier)
        let supported = await availability.supportedLanguages
        var candidates: [SubtitleTranslationLanguageCandidate] = []
        candidates.reserveCapacity(supported.count)
        for language in supported {
            let tag = language.minimalIdentifier
            guard tag.caseInsensitiveCompare(source.minimalIdentifier)
                != .orderedSame else { continue }
            let status = await availability.status(from: source, to: language)
            let mapped: SubtitleTranslationLanguageAvailability
            switch status {
            case .installed: mapped = .installed
            case .supported: mapped = .downloadable
            case .unsupported: mapped = .unsupported
            @unknown default: mapped = .unsupported
            }
            let localized = displayLocale.localizedString(forIdentifier: tag)
                ?? displayLocale.localizedString(
                    forLanguageCode: language.languageCode?.identifier ?? tag
                )
                ?? tag
            candidates.append(
                SubtitleTranslationLanguageCandidate(
                    languageTag: tag,
                    displayName: localized,
                    availability: mapped
                )
            )
        }
        return disambiguated(candidates)
            .sorted {
                $0.displayName.localizedStandardCompare($1.displayName)
                    == .orderedAscending
            }
    }

    static func translate(
        session: TranslationSession,
        sourceSegments: [SubtitleSegment],
        resumeItems: [AppleSubtitleTranslationBatchItem] = [],
        onPartialItems: (([AppleSubtitleTranslationBatchItem]) -> Void)? = nil,
        progress: (Int, Int) -> Void
    ) async throws -> [AppleSubtitleTranslationBatchItem] {
        try await session.prepareTranslation()
        let source = sourceSegments.filter { !$0.isGap }
        let sourceIdentifiers = Set(source.map { $0.id.uuidString })
        var translatedByID: [String: String] = [:]
        // Reuse completed prefix items up to 5 segments before the stop point.
        let safePrefixCount = AnalysisSegmentRollbackPolicy.translationRollbackOffset(
            completedCaptionCount: resumeItems.count
        )
        for item in resumeItems.prefix(safePrefixCount) {
            guard sourceIdentifiers.contains(item.clientIdentifier),
                  !item.translatedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            translatedByID[item.clientIdentifier] = item.translatedText
        }
        var offset = 0
        if safePrefixCount > 0 {
            let firstMissing = source.firstIndex { translatedByID[$0.id.uuidString] == nil } ?? source.count
            offset = firstMissing
            progress(offset, source.count)
        }
        while offset < source.count {
            try Task.checkCancellation()
            let end = min(source.count, offset + maximumBatchSize)
            let page = source[offset..<end]
            let pageIDs = Set(page.map { $0.id.uuidString })
            let batch = page.map {
                TranslationSession.Request(
                    sourceText: $0.text,
                    clientIdentifier: $0.id.uuidString
                )
            }
            let responses = try await session.translations(from: batch)
            for response in responses {
                guard let identifier = response.clientIdentifier,
                      pageIDs.contains(identifier),
                      !response.targetText.trimmingCharacters(
                          in: .whitespacesAndNewlines
                      ).isEmpty else { continue }
                translatedByID[identifier] = response.targetText
            }
            // Apple can omit individual replies even when the batch succeeds.
            for segment in page where translatedByID[segment.id.uuidString] == nil {
                try Task.checkCancellation()
                let response = try await session.translate(segment.text)
                translatedByID[segment.id.uuidString] = try validatedRetry(response.targetText)
            }
            try Task.checkCancellation()
            offset = end
            let partialItems = source.compactMap { segment in
                translatedByID[segment.id.uuidString].map {
                    AppleSubtitleTranslationBatchItem(
                        clientIdentifier: segment.id.uuidString,
                        translatedText: $0
                    )
                }
            }
            onPartialItems?(partialItems)
            progress(offset, source.count)
        }
        guard translatedByID.count == source.count else {
            throw AutoCaptionTranslationError.incompleteResponses
        }
        return source.compactMap { segment in
            translatedByID[segment.id.uuidString].map {
                AppleSubtitleTranslationBatchItem(
                    clientIdentifier: segment.id.uuidString,
                    translatedText: $0
                )
            }
        }
    }

    static func validatedRetry(_ text: String) throws -> String {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AutoCaptionTranslationError.incompleteResponses
        }
        return text
    }

    static func disambiguated(
        _ candidates: [SubtitleTranslationLanguageCandidate]
    ) -> [SubtitleTranslationLanguageCandidate] {
        let counts = Dictionary(
            grouping: candidates,
            by: { $0.displayName.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            ) }
        ).mapValues(\.count)
        return candidates.map { candidate in
            let key = candidate.displayName.folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: Locale(identifier: "en_US_POSIX")
            )
            guard counts[key, default: 0] > 1 else { return candidate }
            return SubtitleTranslationLanguageCandidate(
                languageTag: candidate.languageTag,
                displayName: "\(candidate.displayName) (\(candidate.languageTag))",
                availability: candidate.availability
            )
        }
    }
}
