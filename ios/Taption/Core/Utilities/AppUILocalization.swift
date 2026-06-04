import Foundation
import SwiftUI

struct AppUILocalization: Equatable, Sendable {
    let language: HelpLanguage
    let valuesBySource: [String: String]

    static let english = AppUILocalization(language: .english, valuesBySource: [:])

    func text(_ source: String) -> String {
        guard language.needsTranslation else { return source }
        return valuesBySource[source]?.nonEmptyTrimmed ?? source
    }

    func text(_ source: String, replacements: [String: String]) -> String {
        let resolved = text(source)
        return replacements.reduce(resolved) { partial, entry in
            placeholderVariants(for: entry.key).reduce(partial) { variantResolved, variant in
                variantResolved.replacingOccurrences(of: variant, with: entry.value)
            }
        }
    }

    private func placeholderVariants(for placeholder: String) -> [String] {
        guard placeholder.first == "{",
              placeholder.last == "}",
              placeholder.count > 2 else {
            return [placeholder]
        }

        let token = String(placeholder.dropFirst().dropLast())
        let variants = [
            placeholder,
            "{\(token.lowercased())}",
            "{\(token.uppercased())}",
            "{\(token.prefix(1).uppercased())\(token.dropFirst())}"
        ]

        var seen = Set<String>()
        return variants.filter { seen.insert($0).inserted }
    }
}

struct AppUITranslationEntry: Identifiable, Equatable, Sendable {
    let id: String
    let source: String
}

enum AppUITranslationCatalog {
    static let entries: [AppUITranslationEntry] = AppUIStrings.appUITranslationSourceStrings
        .deduplicated()
        .enumerated()
        .map { index, source in
            AppUITranslationEntry(id: "app-ui.\(index)", source: source)
        }
}

enum AppUIBundledTranslationSource {
    private static let schemaVersion = 1

    static func values(
        for language: HelpLanguage,
        sourceStrings: [String] = AppUIStrings.appUITranslationSourceStrings,
        bundle: Bundle = .main
    ) -> [String: String] {
        guard let seedURL = seedURL(for: language, bundle: bundle),
              let data = try? Data(contentsOf: seedURL) else {
            return [:]
        }
        return values(from: data, for: language, sourceStrings: sourceStrings)
    }

    static func values(
        from data: Data,
        for language: HelpLanguage,
        sourceStrings: [String]
    ) -> [String: String] {
        guard language.needsTranslation,
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schemaVersion == schemaVersion,
              payload.languageID == language.id else {
            return [:]
        }

        let allowedSources = Set(sourceStrings)
        var valuesBySource: [String: String] = [:]
        for entry in payload.entries {
            let source = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let target = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            guard allowedSources.contains(source), !target.isEmpty else {
                continue
            }
            valuesBySource[source] = target
        }
        return valuesBySource
    }

    private static func seedURL(for language: HelpLanguage, bundle: Bundle) -> URL? {
        guard let folderName = seedFolderName(for: language) else { return nil }
        let resourceName = "\(folderName)_menu_settings"
        if let nestedURL = bundle.url(
            forResource: resourceName,
            withExtension: "json",
            subdirectory: "language/\(folderName)"
        ) {
            return nestedURL
        }
        return bundle.url(forResource: resourceName, withExtension: "json")
    }

    private static func seedFolderName(for language: HelpLanguage) -> String? {
        switch language {
        case .korean:
            return "kor"
        case .english, .japanese, .spanish, .french, .german, .portuguese, .hindi, .chineseSimplified:
            return nil
        }
    }

    private struct Payload: Codable {
        let schemaVersion: Int
        let languageID: String
        let namespace: String
        let entries: [Entry]
    }

    private struct Entry: Codable {
        let key: String
        let source: String
        let target: String
    }
}

enum AppUITranslationCache {
    private static let schemaVersion = 1
    private static let folderName = "TaptionAppUITranslationCache"

    static func cachedLocalization(
        for language: HelpLanguage,
        sourceStrings: [String] = AppUIStrings.appUITranslationSourceStrings,
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> AppUILocalization? {
        guard language.needsTranslation else { return .english }

        let sourceSignature = signature(for: sourceStrings)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schemaVersion == schemaVersion,
              payload.languageID == language.id,
              payload.sourceSignature == sourceSignature else {
            return nil
        }

        return AppUILocalization(language: language, valuesBySource: payload.valuesBySource)
    }

    static func store(
        valuesBySource: [String: String],
        for language: HelpLanguage,
        sourceStrings: [String] = AppUIStrings.appUITranslationSourceStrings,
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) {
        guard language.needsTranslation else { return }

        let sourceSignature = signature(for: sourceStrings)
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
            valuesBySource: valuesBySource
        )

        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(payload)
            try data.write(to: url, options: [.atomic])
        } catch {
            try? fileManager.removeItem(at: url)
        }
    }

    static func cacheURL(
        for language: HelpLanguage,
        sourceStrings: [String],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> URL {
        cacheURL(
            for: language,
            sourceSignature: signature(for: sourceStrings),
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
            .appendingPathComponent("app-ui-\(safeLanguageID(language.id))-\(sourceSignature).json")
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

    private static func signature(for strings: [String]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for source in strings.deduplicated() {
            update(&hash, with: source)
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
        let valuesBySource: [String: String]
    }
}

private struct AppUILocalizationEnvironmentKey: EnvironmentKey {
    static let defaultValue = AppUILocalization.english
}

extension EnvironmentValues {
    var appUILocalization: AppUILocalization {
        get { self[AppUILocalizationEnvironmentKey.self] }
        set { self[AppUILocalizationEnvironmentKey.self] = newValue }
    }
}

private extension String {
    var nonEmptyTrimmed: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

private extension Array where Element == String {
    func deduplicated() -> [String] {
        var seen = Set<String>()
        return filter { source in
            guard !seen.contains(source) else { return false }
            seen.insert(source)
            return true
        }
    }
}
