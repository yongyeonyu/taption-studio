import Foundation
import SwiftUI

struct AppUILocalization: Equatable, Sendable {
    let language: HelpLanguage

    static let english = AppUILocalization(language: .english)

    private var localizedBundle: Bundle {
        let langID: String
        switch language {
        case .korean:
            langID = "ko"
        default:
            langID = "en"
        }
        if let path = Bundle.main.path(forResource: langID, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            return bundle
        }
        return .main
    }

    func text(_ source: String) -> String {
        guard language.needsTranslation else { return source }
        return localizedBundle.localizedString(forKey: source, value: source, table: nil)
    }

    func text(key: String, source: String) -> String {
        guard language.needsTranslation else { return source }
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
