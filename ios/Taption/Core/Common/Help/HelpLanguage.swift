import Foundation

enum HelpLanguage: String, CaseIterable, Identifiable, Equatable, Sendable {
    case english = "en"
    case korean = "ko"
    case japanese = "ja"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case portuguese = "pt"
    case hindi = "hi"
    case chineseSimplified = "zh-Hans"

    var id: String { rawValue }

    var localeLanguage: Locale.Language {
        Locale.Language(identifier: rawValue)
    }

    var needsTranslation: Bool {
        self != .english && self != .korean
    }

    var shortLabel: String {
        switch self {
        case .english: "EN"
        case .korean: "KO"
        case .japanese: "JA"
        case .spanish: "ES"
        case .french: "FR"
        case .german: "DE"
        case .portuguese: "PT"
        case .hindi: "HI"
        case .chineseSimplified: "ZH"
        }
    }

    var menuTitle: String {
        switch self {
        case .english: "English"
        case .korean: "한국어"
        case .japanese: "日本語"
        case .spanish: "Español"
        case .french: "Français"
        case .german: "Deutsch"
        case .portuguese: "Português"
        case .hindi: "हिन्दी"
        case .chineseSimplified: "中文"
        }
    }

    var helpScreenTitle: String {
        switch self {
        case .english: "Help"
        case .korean: "도움말"
        case .japanese: "ヘルプ"
        case .spanish: "Ayuda"
        case .french: "Aide"
        case .german: "Hilfe"
        case .portuguese: "Ajuda"
        case .hindi: "सहायता"
        case .chineseSimplified: "帮助"
        }
    }

    var helpScreenSubtitle: String {
        switch self {
        case .english: "Feature guide for the mobile subtitle editor."
        case .korean: "모바일 자막 편집기 기능 안내."
        case .japanese: "モバイル字幕エディタの機能ガイド。"
        case .spanish: "Guía de funciones del editor móvil de subtítulos."
        case .french: "Guide des fonctions de l'éditeur mobile de sous-titres."
        case .german: "Funktionsleitfaden für den mobilen Untertitel-Editor."
        case .portuguese: "Guia de recursos do editor móvel de legendas."
        case .hindi: "मोबाइल सबटाइटल एडिटर की सुविधा गाइड."
        case .chineseSimplified: "移动字幕编辑器功能指南。"
        }
    }

    static func resolved(
        forVoiceInputLocaleIdentifier localeIdentifier: String?,
        deviceLocaleIdentifier: String = Locale.preferredLanguages.first ?? Locale.current.identifier
    ) -> HelpLanguage {
        if let localeIdentifier,
           let explicitLanguage = matchingLocaleIdentifier(localeIdentifier) {
            return explicitLanguage
        }
        return matchingLocaleIdentifier(deviceLocaleIdentifier) ?? .english
    }

    /// The language Help (and the rest of the UI) is READ in.
    ///
    /// Owner 2026-09-17: the display language must come from the DEVICE, never
    /// from `EditorInterfaceSettings.voiceInputLocaleIdentifier`. That setting
    /// is a *speech recognition* preference: it is persisted, it is a perfectly
    /// normal thing for a Korean user to pin to `en-US`, and while it is set
    /// `resolved(forVoiceInputLocaleIdentifier:)` never consults the device —
    /// so Help silently stayed English and the automatic translation task was
    /// never even started.
    ///
    /// The whole preferred-languages list is walked, not just the first entry:
    /// iOS keeps the ordered list, so a device can be `ja` with an
    /// unsupported language first and still resolve to Japanese.
    static func resolvedForDisplay(
        preferredLanguageIdentifiers: [String] = Locale.preferredLanguages,
        localeIdentifier: String = Locale.current.identifier
    ) -> HelpLanguage {
        for identifier in preferredLanguageIdentifiers
        where !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let language = matchingLocaleIdentifier(identifier) {
                return language
            }
        }
        return matchingLocaleIdentifier(localeIdentifier) ?? .english
    }

    private static func matchingLocaleIdentifier(_ localeIdentifier: String) -> HelpLanguage? {
        let normalized = localeIdentifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard !normalized.isEmpty else { return nil }

        if normalized.hasPrefix("zh") || normalized.hasPrefix("cmn") {
            return .chineseSimplified
        }

        let primaryLanguage = normalized.split(separator: "-").first.map(String.init) ?? normalized
        return allCases.first { $0.rawValue.lowercased() == primaryLanguage }
    }

    func immediateLocalizedTopics(from topics: [HelpTopic]) -> [HelpTopic] {
        guard self != .english else { return topics }
        if self == .korean {
            let localized = AppLanguageCatalog.helpTopics(language: .korean)
            // A missing/undecodable Korean catalog is the only whole-list
            // fallback: there is nothing to translate from.
            guard !localized.isEmpty else { return topics }
            // Match by id, not by whole-list equality. A caller may legitimately
            // pass a SUBSET of the catalog while composing a focused Help view.
            //
            // Per-topic fallback (2026-09-17): the previous whole-list
            // `allSatisfy` guard meant ONE topic without Korean copy reverted
            // the ENTIRE Korean Help to English — which is exactly the
            // "translation does not work" symptom after every content edit.
            // A single untranslated topic now degrades on its own.
            let localizedByID = Dictionary(
                localized.map { ($0.id, $0) },
                uniquingKeysWith: { first, _ in first }
            )
            return topics.map { localizedByID[$0.id] ?? $0 }
        }
        // N/A languages show the editable English base immediately. The Help
        // screen then runs Apple Translation from English and caches the result.
        return topics
    }

}

enum HelpLegalTopicPolicy {
    static let reviewedSourceTopicIDs: Set<String> = [
        "help-privacy-policy",
        "help-open-source-licenses"
    ]

    static func requiresReviewedSource(_ topic: HelpTopic) -> Bool {
        reviewedSourceTopicIDs.contains(topic.id)
    }
}

enum HelpTranslationCache {
    private static let schemaVersion = 2
    private static let folderName = "TaptionHelpTranslationCache"
    private static let maximumExpandedByteCount = 16 * 1_024 * 1_024

    static func cachedTopics(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> [HelpTopic]? {
        guard language.needsTranslation else { return sourceTopics }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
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
              payload.schemaVersion == schemaVersion,
              payload.languageID == language.id,
              payload.sourceSignature == sourceSignature,
              topicsMatch(payload.topics, sourceTopics: sourceTopics) else {
            return nil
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
        return payload.topics
    }

    static func store(
        _ topics: [HelpTopic],
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        values: [String: String] = [:],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) {
        guard language.needsTranslation,
              topicsMatch(topics, sourceTopics: sourceTopics) else {
            return
        }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        let payload = Payload(
            schemaVersion: schemaVersion,
            languageID: language.id,
            sourceSignature: sourceSignature,
            topics: topics,
            values: values.isEmpty ? nil : values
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
            // The cache is an optimisation: a failed write must not change the
            // outcome, but it used to be invisible. Log it so a language that
            // never caches can be diagnosed from the diagnostics log.
            Self.logCacheWriteFailure(language: language, url: url, error: error)
        }
    }

    private nonisolated static func logCacheWriteFailure(
        language: HelpLanguage,
        url: URL,
        error: Error
    ) {
        AutomationLogger.shared.log(
            "help_language_cache_write_failed",
            fields: [
                "status": .string("error"),
                "language": .string(language.id),
                "path": .string(AutomationLogger.pathTail(url)),
                "reason": .string(error.localizedDescription)
            ]
        )
    }

    static func cacheURL(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> URL {
        cacheURL(
            for: language,
            sourceSignature: signature(for: sourceTopics),
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
    }

    private static func cacheURL(
        for language: HelpLanguage,
        sourceSignature: String,
        fileManager: FileManager,
        rootDirectory: URL?
    ) -> URL {
        cacheRoot(fileManager: fileManager, rootDirectory: rootDirectory)
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent("help-\(safeLanguageID(language.id))-\(sourceSignature).json")
    }

    private static func cacheRoot(
        fileManager: FileManager,
        rootDirectory: URL?
    ) -> URL {
        if let rootDirectory {
            return rootDirectory
        }
        return fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    private static func safeLanguageID(_ languageID: String) -> String {
        languageID
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: "/", with: "_")
    }

    private static func topicsMatch(_ topics: [HelpTopic], sourceTopics: [HelpTopic]) -> Bool {
        guard topics.map(\.id) == sourceTopics.map(\.id) else { return false }
        return zip(topics, sourceTopics).allSatisfy { cachedTopic, sourceTopic in
            cachedTopic.slides.map(\.id) == sourceTopic.slides.map(\.id)
                && zip(cachedTopic.slides, sourceTopic.slides).allSatisfy {
                    $0.imageName == $1.imageName
                }
        }
    }

    private static func signature(for topics: [HelpTopic]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for topic in topics {
            update(&hash, with: topic.id)
            update(&hash, with: topic.title)
            update(&hash, with: topic.summary)
            for slide in topic.slides {
                update(&hash, with: slide.id)
                update(&hash, with: slide.imageName ?? "")
                update(&hash, with: slide.description)
            }
        }
        return String(hash, radix: 16)
    }

    private static func update(_ hash: inout UInt64, with value: String) {
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        hash ^= 0xff
        hash &*= 1_099_511_628_211
    }

    private struct Payload: Codable {
        let schemaVersion: Int
        let languageID: String
        let sourceSignature: String
        let topics: [HelpTopic]
        /// Raw on-device translation map (entry id -> translated text), including
        /// `help.guide.item.<slideID>` guide-title keys that are NOT carried on
        /// `HelpTopic` and therefore cannot be recovered from `topics` alone.
        /// Without this the Help guide list reverted to English even after the
        /// topic bodies were translated. Optional so caches written before
        /// 2026-09-17 keep decoding (older payloads simply yield no guide-title
        /// translations until the next re-translation).
        let values: [String: String]?
    }

    /// Loads the raw translated-entry map persisted by `store(_:for:sourceTopics:values:)`,
    /// validating the same signature the topic cache uses. Returns `nil` on a
    /// miss/expiry, `[:]` only when the language does not need translation.
    static func cachedAutomaticTranslations(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> [String: String]? {
        guard language.needsTranslation else { return [:] }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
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
              payload.schemaVersion == schemaVersion,
              payload.languageID == language.id,
              payload.sourceSignature == sourceSignature,
              topicsMatch(payload.topics, sourceTopics: sourceTopics) else {
            return nil
        }
        return payload.values ?? [:]
    }
}
