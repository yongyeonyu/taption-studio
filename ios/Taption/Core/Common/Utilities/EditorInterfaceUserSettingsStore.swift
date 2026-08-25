import Foundation
import TaptionThemeKit

struct EditorInterfaceCustomThemeCatalogDocument: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    let schemaVersion: Int
    let customTheme: EditorThemeCustomPalette

    init(customTheme: EditorThemeCustomPalette) {
        schemaVersion = Self.currentSchemaVersion
        self.customTheme = customTheme
    }

    func validatedTheme() throws -> EditorThemeCustomPalette {
        guard schemaVersion == Self.currentSchemaVersion else {
            throw EditorInterfaceCustomThemeCatalogError.unsupportedSchema(schemaVersion)
        }
        try customTheme.validate(in: .bundled)
        return customTheme
    }
}

enum EditorInterfaceCustomThemeCatalogError: Error, Equatable {
    case unsupportedSchema(Int)
}

struct EditorInterfaceUserSettingsStore: Sendable {
    let baseDirectoryURL: URL
    let settingsURL: URL
    let customThemeCatalogURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.settingsURL = resolvedBaseDirectoryURL.appendingPathComponent("user_settings.json")
        self.customThemeCatalogURL = resolvedBaseDirectoryURL.appendingPathComponent(
            "custom_theme.json"
        )
    }

    var hasSavedSettings: Bool {
        FileManager.default.fileExists(atPath: settingsURL.path)
    }

    func loadSavedSettings() -> EditorInterfaceSettings? {
        guard hasSavedSettings else { return nil }
        do {
            let data = try Data(contentsOf: settingsURL)
            let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
            return resolvingCustomThemeCatalog(in: decoded)
        } catch {
            return nil
        }
    }

    func load(defaultSettings: EditorInterfaceSettings = .factoryDefault) -> EditorInterfaceSettings {
        loadSavedSettings() ?? resolvingCustomThemeCatalog(in: defaultSettings)
    }

    func save(_ settings: EditorInterfaceSettings) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        try saveCustomTheme(settings.normalized.customTheme)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings.normalized)
        try data.write(to: settingsURL, options: .atomic)
    }

    func saveCustomTheme(_ customTheme: EditorThemeCustomPalette?) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        guard let customTheme else {
            guard FileManager.default.fileExists(atPath: customThemeCatalogURL.path) else {
                return
            }
            try FileManager.default.removeItem(at: customThemeCatalogURL)
            return
        }
        try customTheme.validate(in: .bundled)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(
            EditorInterfaceCustomThemeCatalogDocument(customTheme: customTheme)
        )
        try data.write(to: customThemeCatalogURL, options: .atomic)
    }

    func removeSavedSettings() throws {
        if FileManager.default.fileExists(atPath: customThemeCatalogURL.path) {
            try FileManager.default.removeItem(at: customThemeCatalogURL)
        }
        guard hasSavedSettings else { return }
        try FileManager.default.removeItem(at: settingsURL)
    }

    private func resolvingCustomThemeCatalog(
        in settings: EditorInterfaceSettings
    ) -> EditorInterfaceSettings {
        var resolved = settings
        if !FileManager.default.fileExists(atPath: customThemeCatalogURL.path),
           let legacyCustomTheme = resolved.customTheme,
           (try? legacyCustomTheme.validate(in: .bundled)) != nil {
            try? saveCustomTheme(legacyCustomTheme)
            return resolved.normalized
        }
        guard let data = try? Data(contentsOf: customThemeCatalogURL),
              let document = try? JSONDecoder().decode(
                  EditorInterfaceCustomThemeCatalogDocument.self,
                  from: data
              ),
              let customTheme = try? document.validatedTheme() else {
            resolved.customTheme = nil
            if resolved.accentTheme == .custom {
                resolved.accentTheme = .blue
            }
            return resolved.normalized
        }
        resolved.customTheme = customTheme
        return resolved.normalized
    }

    private static func defaultBaseDirectoryURL() -> URL {
        let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        return applicationSupport
            .appendingPathComponent("Taption", isDirectory: true)
            .appendingPathComponent("Settings", isDirectory: true)
    }
}
