import Foundation
import OSLog
import SwiftUI

#if DEBUG
private let appUILocalizationLogger = Logger(
    subsystem: "com.taption.studio",
    category: "AppUILocalization"
)
#endif

struct AppUILocalization: Equatable, Sendable {
    let language: HelpLanguage
    let automaticTranslations: [String: String]

    init(
        language: HelpLanguage,
        automaticTranslations: [String: String] = [:]
    ) {
        self.language = language
        self.automaticTranslations = automaticTranslations
    }

    static let english = AppUILocalization(language: .english)

    private var localizedBundle: Bundle {
        let langID: String
        switch language {
        case .english: langID = "en"
        case .korean: langID = "ko"
        case .japanese: langID = "ja"
        case .spanish: langID = "es"
        case .french: langID = "fr"
        case .german: langID = "de"
        case .portuguese: langID = "pt"
        case .hindi: langID = "hi"
        case .chineseSimplified: langID = "zh-Hans"
        }
        #if DEBUG
        // Fallback specifically for testing environments where the bundle structure lacks localized subdirectories:
        let fileURL = URL(fileURLWithPath: #filePath)
        let resourcesURL = fileURL
            .deletingLastPathComponent() // Utilities/
            .deletingLastPathComponent() // Common/
            .deletingLastPathComponent() // Core/
            .deletingLastPathComponent() // Taption/
            .appendingPathComponent("Resources")
        if let parentBundle = Bundle(url: resourcesURL),
           let path = parentBundle.path(forResource: langID, ofType: "lproj"),
           let localized = Bundle(path: path) {
            return localized
        }
        #endif
        var bundles = [Bundle.main]
        if let appBundle = Bundle(identifier: "com.taption.studio") {
            bundles.append(appBundle)
        }
        bundles += Bundle.allBundles
        for bundle in bundles {
            if let path = bundle.path(forResource: langID, ofType: "lproj"),
               let localized = Bundle(path: path) {
                return localized
            }
        }
        return .main
    }

    func text(_ source: String) -> String {
        if let catalogText = AppLanguageCatalog.localizedText(
            source: source,
            language: language,
            automaticTranslations: automaticTranslations
        ) {
            return catalogText
        }
        #if DEBUG
        let langID: String
        switch language {
        case .korean: langID = "ko"
        case .japanese: langID = "ja"
        case .spanish: langID = "es"
        case .french: langID = "fr"
        case .german: langID = "de"
        case .portuguese: langID = "pt"
        case .hindi: langID = "hi"
        case .chineseSimplified: langID = "zh-Hans"
        default: langID = "en"
        }
        if let dict = AppUILocalizationCache.fallbackDictionary(for: langID),
           let translated = dict[source] {
            return translated
        }
        #endif
        return localizedBundle.localizedString(forKey: source, value: source, table: nil)
    }

    func text(key: String, source: String) -> String {
        if let catalogText = AppLanguageCatalog.localizedText(
            key: key,
            source: source,
            language: language,
            automaticTranslations: automaticTranslations
        ) {
            return catalogText
        }
        #if DEBUG
        let langID: String
        switch language {
        case .korean: langID = "ko"
        case .japanese: langID = "ja"
        case .spanish: langID = "es"
        case .french: langID = "fr"
        case .german: langID = "de"
        case .portuguese: langID = "pt"
        case .hindi: langID = "hi"
        case .chineseSimplified: langID = "zh-Hans"
        default: langID = "en"
        }
        if let dict = AppUILocalizationCache.fallbackDictionary(for: langID) {
            if let translated = dict[key] {
                return translated
            }
            if let translated = dict[source] {
                return translated
            }
        }
        #endif
        let localizedVal = localizedBundle.localizedString(forKey: key, value: nil, table: nil)
        if localizedVal == key || localizedVal.isEmpty {
            return text(source)
        }
        return localizedVal
    }

    func text(_ source: String, replacements: [String: String]) -> String {
        let resolved = text(source)
        var updatedReplacements = replacements
        if let countValue = replacements["{count}"] {
            updatedReplacements["{수}"] = countValue
            updatedReplacements["{개수}"] = countValue
        }
        return updatedReplacements.reduce(resolved) { partial, entry in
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

private struct AppUILocalizationEnvironmentKey: EnvironmentKey {
    static let defaultValue = AppUILocalization.english
}

extension EnvironmentValues {
    var appUILocalization: AppUILocalization {
        get { self[AppUILocalizationEnvironmentKey.self] }
        set { self[AppUILocalizationEnvironmentKey.self] = newValue }
    }
}

#if DEBUG
private enum AppUILocalizationCache {
    static var cachedDictionaries: [String: [String: String]] = [:]
    static let lock = NSLock()

    static func fallbackDictionary(for langID: String) -> [String: String]? {
        lock.lock()
        defer { lock.unlock() }

        if let cached = cachedDictionaries[langID] {
            return cached
        }

        let fileURL = URL(fileURLWithPath: #filePath)
        let resourcesURL = fileURL
            .deletingLastPathComponent() // Utilities/
            .deletingLastPathComponent() // Common/
            .deletingLastPathComponent() // Core/
            .deletingLastPathComponent() // Taption/
            .appendingPathComponent("Resources")

        let stringsFileURL = resourcesURL
            .appendingPathComponent("\(langID).lproj")
            .appendingPathComponent("Localizable.strings")

        guard FileManager.default.fileExists(atPath: stringsFileURL.path) else {
            return nil
        }

        do {
            let data = try Data(contentsOf: stringsFileURL)
            if let plist = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: String] {
                cachedDictionaries[langID] = plist
                return plist
            }
        } catch {
            appUILocalizationLogger.error(
                "Failed to load strings file for language \(langID, privacy: .public): \(error.localizedDescription, privacy: .public)"
            )
        }
        return nil
    }
}
#endif
