import Foundation
import OSLog

private let appLanguageCatalogLogger = Logger(
    subsystem: "com.taption.studio",
    category: "AppLanguageCatalog"
)

struct AppLanguageCatalogEntry: Codable, Equatable, Sendable {
    let variable: String
    let source: String
    let key: String?
    let eng: String
    let kor: String
    let jpn: String
    let spa: String
    let fra: String
    let deu: String
    let por: String
    let hin: String
    let zho: String
    let emitSource: Bool?
    let screen: String
    let kind: String?
    let topicID: String?
    let topicOrder: Int?
    let slideID: String?
    let slideOrder: Int?
    let imageName: String?
    let clipName: String?
    /// Fine-grained sub-category key for a `helpSlide`, authored in
    /// `Language/screens/help*.json`. `nil` for non-slide entries and for
    /// slides not yet grouped. The reader sees the localized `help.group.<key>`
    /// label, never this raw key. Optional so pre-2026-09-17 catalogs decode.
    let group: String?

    private static let notAvailable = "N/A"

    func authoredText(for language: HelpLanguage) -> String? {
        let value: String
        switch language {
        case .english:
            value = eng
        case .korean:
            value = kor
        case .japanese:
            value = jpn
        case .spanish:
            value = spa
        case .french:
            value = fra
        case .german:
            value = deu
        case .portuguese:
            value = por
        case .hindi:
            value = hin
        case .chineseSimplified:
            value = zho
        }

        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != Self.notAvailable else {
            return nil
        }
        return value
    }

    var needsAutomaticTranslation: Bool {
        kind == nil
    }
}

struct AppLanguageTranslationRequest: Equatable, Sendable {
    let variable: String
    let sourceText: String
}

enum AppLanguageCatalog {
    private struct Payload: Decodable {
        let schemaVersion: Int
        let signature: String
        let entries: [AppLanguageCatalogEntry]
    }

    private struct Storage: Sendable {
        let signature: String
        let entries: [AppLanguageCatalogEntry]
        let byVariable: [String: AppLanguageCatalogEntry]
        let byKey: [String: AppLanguageCatalogEntry]
        let bySource: [String: AppLanguageCatalogEntry]
        let templateEntries: [TemplateMatcher]
    }

    /// One template entry with its source pattern compiled once at catalog
    /// load. `NSRegularExpression` matching is thread-safe; compiling it per
    /// lookup made every uncatalogued `text(_:)` call compile two expressions
    /// per template entry.
    private struct TemplateMatcher: @unchecked Sendable {
        let entry: AppLanguageCatalogEntry
        let expression: NSRegularExpression
        let placeholders: [String]
        let literalLength: Int
    }

    private static let storage: Storage = loadStorage()

    static var signature: String {
        storage.signature
    }

    static var entryCount: Int {
        storage.entries.count
    }

    static func entry(
        key: String? = nil,
        source: String
    ) -> AppLanguageCatalogEntry? {
        if let key, let keyed = storage.byKey[key] {
            return keyed
        }
        return storage.bySource[source]
    }

    static func authoredText(
        variable: String,
        language: HelpLanguage
    ) -> String? {
        storage.byVariable[variable]?.authoredText(for: language)
    }

    static func localizedText(
        key: String? = nil,
        source: String,
        language: HelpLanguage,
        automaticTranslations: [String: String]
    ) -> String? {
        if let entry = entry(key: key, source: source) {
            return resolvedText(
                entry,
                language: language,
                automaticTranslations: automaticTranslations
            )
        }

        // An empty source is never a template instance. Placeholder-only
        // templates such as "{stage}{range}{progress}" compile to
        // `^(.*?)(.*?)(.*?)$`, which matches "" and would resolve a key-only
        // lookup for an unkeyed entry to an empty string instead of letting the
        // caller fall back to the bundle strings.
        guard !source.isEmpty else { return nil }

        for matcher in storage.templateEntries {
            guard let replacements = templateReplacements(
                matcher,
                resolvedSource: source
            ) else {
                continue
            }
            let template = resolvedText(
                matcher.entry,
                language: language,
                automaticTranslations: automaticTranslations
            )
            return replacements.reduce(template) { partial, replacement in
                partial.replacingOccurrences(
                    of: replacement.key,
                    with: replacement.value
                )
            }
        }
        return nil
    }

    static func automaticTranslationRequests(
        for language: HelpLanguage,
        excluding cachedVariables: Set<String> = []
    ) -> [AppLanguageTranslationRequest] {
        guard language != .english else { return [] }
        return storage.entries.compactMap { entry in
            guard entry.needsAutomaticTranslation,
                  entry.authoredText(for: language) == nil,
                  !cachedVariables.contains(entry.variable) else {
                return nil
            }
            return AppLanguageTranslationRequest(
                variable: entry.variable,
                sourceText: entry.eng
            )
        }
    }

    static func helpTopics(
        language: HelpLanguage,
        automaticTranslations: [String: String] = [:]
    ) -> [HelpTopic] {
        let helpEntries = storage.entries.filter { $0.kind != nil }
        let topicIDs = Dictionary(
            grouping: helpEntries.compactMap { entry -> AppLanguageCatalogEntry? in
                guard entry.topicID != nil else { return nil }
                return entry
            },
            by: { $0.topicID ?? "" }
        )

        return topicIDs.compactMap { topicID, entries -> HelpTopic? in
            guard !topicID.isEmpty,
                  let titleEntry = entries.first(where: { $0.kind == "helpTopicTitle" }),
                  let summaryEntry = entries.first(where: { $0.kind == "helpTopicSummary" }) else {
                return nil
            }

            let title = resolvedHelpText(
                titleEntry,
                language: language,
                automaticTranslations: automaticTranslations
            )
            let summary = resolvedHelpText(
                summaryEntry,
                language: language,
                automaticTranslations: automaticTranslations
            )
            let slides = entries
                .filter { $0.kind == "helpSlide" }
                .sorted {
                    ($0.slideOrder ?? .max, $0.variable)
                        < ($1.slideOrder ?? .max, $1.variable)
                }
                .map { entry in
                    HelpSlide(
                        id: entry.slideID ?? entry.variable,
                        imageName: entry.imageName,
                        description: resolvedHelpText(
                            entry,
                            language: language,
                            automaticTranslations: automaticTranslations
                        ),
                        group: entry.group,
                        clipName: entry.clipName
                    )
                }
            return HelpTopic(
                id: topicID,
                title: title,
                summary: summary,
                slides: slides
            )
        }
        .sorted { lhs, rhs in
            let leftOrder = topicIDs[lhs.id]?
                .compactMap(\.topicOrder)
                .min() ?? .max
            let rightOrder = topicIDs[rhs.id]?
                .compactMap(\.topicOrder)
                .min() ?? .max
            return (leftOrder, lhs.id) < (rightOrder, rhs.id)
        }
    }

    static func helpCatalogHasCompleteStructure() -> Bool {
        let topics = helpTopics(language: .english)
        guard !topics.isEmpty else { return false }
        return topics.allSatisfy {
            !$0.title.isEmpty && !$0.summary.isEmpty && !$0.slides.isEmpty
        }
    }

    private static func resolvedHelpText(
        _ entry: AppLanguageCatalogEntry,
        language: HelpLanguage,
        automaticTranslations: [String: String]
    ) -> String {
        entry.authoredText(for: language)
            ?? automaticTranslations[entry.variable]
            ?? entry.eng
    }

    private static func loadStorage() -> Storage {
        guard let data = catalogData(),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schemaVersion == 2 else {
            appLanguageCatalogLogger.fault(
                "LanguageCatalog.json is missing or invalid; using English source fallbacks."
            )
            return Storage(
                signature: "missing",
                entries: [],
                byVariable: [:],
                byKey: [:],
                bySource: [:],
                templateEntries: []
            )
        }

        var byVariable: [String: AppLanguageCatalogEntry] = [:]
        var byKey: [String: AppLanguageCatalogEntry] = [:]
        var bySource: [String: AppLanguageCatalogEntry] = [:]
        for entry in payload.entries {
            byVariable[entry.variable] = entry
            if let key = entry.key {
                byKey[key] = entry
            }
            if let existing = bySource[entry.source] {
                if existing.emitSource == false && entry.emitSource != false {
                    bySource[entry.source] = entry
                }
            } else {
                bySource[entry.source] = entry
            }
        }

        return Storage(
            signature: payload.signature,
            entries: payload.entries,
            byVariable: byVariable,
            byKey: byKey,
            bySource: bySource,
            templateEntries: payload.entries
                .filter { containsTemplatePlaceholder($0.source) }
                .compactMap(makeTemplateMatcher)
                .sorted { lhs, rhs in
                    // Placeholder names are not matching context. Prefer fixed
                    // copy so "{value1} {value2}" cannot hide "Rules ({value1})".
                    if lhs.literalLength != rhs.literalLength {
                        return lhs.literalLength > rhs.literalLength
                    }
                    if lhs.entry.source.count != rhs.entry.source.count {
                        return lhs.entry.source.count > rhs.entry.source.count
                    }
                    return lhs.entry.variable < rhs.entry.variable
                }
        )
    }

    private static func resolvedText(
        _ entry: AppLanguageCatalogEntry,
        language: HelpLanguage,
        automaticTranslations: [String: String]
    ) -> String {
        if let authored = entry.authoredText(for: language) {
            return authored
        }
        if let automatic = automaticTranslations[entry.variable],
           !automatic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return automatic
        }
        return entry.eng
    }

    private static func containsTemplatePlaceholder(_ value: String) -> Bool {
        value.range(
            of: #"\{[A-Za-z][A-Za-z0-9_]*\}"#,
            options: .regularExpression
        ) != nil
    }

    private static let placeholderExpression = try? NSRegularExpression(
        pattern: #"\{[A-Za-z][A-Za-z0-9_]*\}"#
    )

    private static func makeTemplateMatcher(
        _ entry: AppLanguageCatalogEntry
    ) -> TemplateMatcher? {
        let pattern = entry.source
        guard let placeholderExpression else { return nil }
        let patternRange = NSRange(
            pattern.startIndex..<pattern.endIndex,
            in: pattern
        )
        let placeholderMatches = placeholderExpression.matches(
            in: pattern,
            range: patternRange
        )
        guard !placeholderMatches.isEmpty else { return nil }

        var regex = "^"
        var placeholders: [String] = []
        var literalLength = 0
        var cursor = pattern.startIndex
        for match in placeholderMatches {
            guard let placeholderRange = Range(match.range, in: pattern) else {
                return nil
            }
            let literal = String(pattern[cursor..<placeholderRange.lowerBound])
            literalLength += literal.count
            regex += NSRegularExpression.escapedPattern(for: literal)
            regex += "(.*?)"
            placeholders.append(String(pattern[placeholderRange]))
            cursor = placeholderRange.upperBound
        }
        let suffix = String(pattern[cursor...])
        literalLength += suffix.count
        regex += NSRegularExpression.escapedPattern(for: suffix)
        regex += "$"

        guard let expression = try? NSRegularExpression(
            pattern: regex,
            options: [.dotMatchesLineSeparators]
        ) else {
            return nil
        }
        return TemplateMatcher(
            entry: entry,
            expression: expression,
            placeholders: placeholders,
            literalLength: literalLength
        )
    }

    private static func templateReplacements(
        _ matcher: TemplateMatcher,
        resolvedSource: String
    ) -> [String: String]? {
        let expression = matcher.expression
        let placeholders = matcher.placeholders
        let sourceRange = NSRange(
            resolvedSource.startIndex..<resolvedSource.endIndex,
            in: resolvedSource
        )
        guard let match = expression.firstMatch(
            in: resolvedSource,
            range: sourceRange
        ) else {
            return nil
        }

        var replacements: [String: String] = [:]
        for (index, placeholder) in placeholders.enumerated() {
            let captureIndex = index + 1
            guard captureIndex < match.numberOfRanges,
                  let captureRange = Range(
                    match.range(at: captureIndex),
                    in: resolvedSource
                  ) else {
                return nil
            }
            replacements[placeholder] = String(resolvedSource[captureRange])
        }
        return replacements
    }

    private static func catalogData() -> Data? {
        let bundles = [Bundle.main]
            + Bundle.allBundles
            + Bundle.allFrameworks
        for bundle in bundles {
            if let url = bundle.url(
                forResource: "LanguageCatalog",
                withExtension: "json"
            ),
               let data = try? Data(contentsOf: url) {
                return data
            }
        }

        #if DEBUG
        let sourceURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Utilities
            .deletingLastPathComponent() // Common
            .deletingLastPathComponent() // Core
            .deletingLastPathComponent() // Taption
            .appendingPathComponent("Resources")
            .appendingPathComponent("LanguageCatalog.json")
        return try? Data(contentsOf: sourceURL)
        #else
        return nil
        #endif
    }
}

enum AppLanguageTranslationCache {
    private static let maximumExpandedByteCount = 8 * 1_024 * 1_024

    private struct Payload: Codable {
        let schemaVersion: Int
        let catalogSignature: String
        let languageID: String
        let values: [String: String]
    }

    static func load(
        language: HelpLanguage,
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> [String: String] {
        guard language != .english else { return [:] }
        let url = cacheURL(
            language: language,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        guard let storedData = try? TaptionManagedCacheTransactionCoordinator
                .withActiveStorage(url, {
                    try Data(contentsOf: url)
                }),
              storedData.count <= maximumExpandedByteCount * 2 + 1_024,
              let data = TaptionGzip.decodeCompatible(
                storedData,
                maximumOutputByteCount: maximumExpandedByteCount
              ),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schemaVersion == 1,
              payload.catalogSignature == AppLanguageCatalog.signature,
              payload.languageID == language.id else {
            return [:]
        }
        if TaptionGzip.compatibleStorageFormat(of: storedData) != .versioned {
            _ = try? TaptionManagedCacheTransactionCoordinator
                .withExclusiveStorageIfIdle(url) {
                    guard try Data(contentsOf: url) == storedData else { return }
                    _ = try TaptionGzip.writeVersionedCompressedAtomically(
                        data,
                        to: url,
                        maximumInputByteCount: Int64(maximumExpandedByteCount)
                    )
                }
        }
        return payload.values
    }

    static func store(
        _ values: [String: String],
        language: HelpLanguage,
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) {
        guard language != .english else { return }
        let url = cacheURL(
            language: language,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        let payload = Payload(
            schemaVersion: 1,
            catalogSignature: AppLanguageCatalog.signature,
            languageID: language.id,
            values: values
        )
        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(payload)
            try TaptionManagedCacheTransactionCoordinator.withActiveStorage(url) {
                _ = try TaptionGzip.writeVersionedCompressedAtomically(
                    data,
                    to: url,
                    maximumInputByteCount: Int64(maximumExpandedByteCount)
                )
            }
        } catch {
            appLanguageCatalogLogger.error(
                "Failed to store automatic UI translation cache: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    static func cacheURL(
        language: HelpLanguage,
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> URL {
        let root = rootDirectory
            ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return root
            .appendingPathComponent("TaptionUILanguageCache", isDirectory: true)
            .appendingPathComponent(
                "ui-\(language.id)-\(AppLanguageCatalog.signature).json"
            )
    }
}
