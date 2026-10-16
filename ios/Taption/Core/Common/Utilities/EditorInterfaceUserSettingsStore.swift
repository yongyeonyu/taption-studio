import Foundation
import TaptionFileSupportKit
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

enum KeyboardShortcutPreferenceStoreError: Error, Equatable {
    case invalidOverrides
}

struct EditorInterfaceUserSettingsStore: Sendable {
    let baseDirectoryURL: URL
    let settingsURL: URL
    /// Legacy single-palette location retained only for one-time migration.
    let customThemeCatalogURL: URL
    let userThemeCatalogURL: URL
    let keyboardShortcutPreferencesURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.settingsURL = resolvedBaseDirectoryURL.appendingPathComponent("user_settings.json")
        self.customThemeCatalogURL = resolvedBaseDirectoryURL.appendingPathComponent(
            "custom_theme.json"
        )
        self.userThemeCatalogURL = resolvedBaseDirectoryURL.appendingPathComponent(
            "custom_themes.json"
        )
        self.keyboardShortcutPreferencesURL = resolvedBaseDirectoryURL.appendingPathComponent(
            "keyboard_shortcuts.json"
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
        let normalized = try saveUserThemeSelection(settings.normalized)
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        let data = try encoder.encode(normalized)
        try data.write(to: settingsURL, options: .atomic)
    }

    func loadKeyboardShortcutOverrides() -> [KeyboardShortcutCatalog.Override] {
        guard let data = try? Data(contentsOf: keyboardShortcutPreferencesURL),
              let document = try? JSONDecoder().decode(
                KeyboardShortcutCatalog.PreferencesDocument.self,
                from: data
              ),
              document.validated() else { return [] }
        return document.overrides
    }

    func saveKeyboardShortcutOverrides(
        _ overrides: [KeyboardShortcutCatalog.Override]
    ) throws {
        guard KeyboardShortcutCatalog.validationError(
            for: overrides
        ) == nil else {
            throw KeyboardShortcutPreferenceStoreError.invalidOverrides
        }
        let document = KeyboardShortcutCatalog.PreferencesDocument(overrides: overrides)
        guard document.validated() else {
            throw KeyboardShortcutPreferenceStoreError.invalidOverrides
        }
        try FileManager.default.createDirectory(
            at: baseDirectoryURL,
            withIntermediateDirectories: true
        )
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        try encoder.encode(document).write(to: keyboardShortcutPreferencesURL, options: .atomic)
    }

    func resetKeyboardShortcutOverrides() throws {
        guard FileManager.default.fileExists(atPath: keyboardShortcutPreferencesURL.path) else {
            return
        }
        try FileManager.default.removeItem(at: keyboardShortcutPreferencesURL)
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
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        let data = try encoder.encode(
            EditorInterfaceCustomThemeCatalogDocument(customTheme: customTheme)
        )
        try data.write(to: customThemeCatalogURL, options: .atomic)
    }

    func loadUserThemeCatalog() -> EditorInterfaceUserThemeCatalogDocument {
        (try? loadMutableUserThemeCatalog()) ?? .empty
    }

    func saveUserThemeCatalog(
        _ catalog: EditorInterfaceUserThemeCatalogDocument
    ) throws {
        try catalog.validated()
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = TaptionJSONFileStore.makeEncoder(.prettySorted)
        try encoder.encode(catalog).write(to: userThemeCatalogURL, options: .atomic)
    }

    func createUserTheme(
        name: String,
        palette: EditorThemeCustomPalette,
        duplicateNamePolicy: EditorInterfaceUserThemeDuplicateNamePolicy = .reject,
        now: Date = Date()
    ) throws -> EditorInterfaceUserTheme {
        let result = try loadMutableUserThemeCatalog().inserting(
            name: name,
            palette: palette,
            now: now,
            duplicateNamePolicy: duplicateNamePolicy
        )
        try saveUserThemeCatalog(result.catalog)
        return result.theme
    }

    func updateUserTheme(
        id: UUID,
        name: String? = nil,
        palette: EditorThemeCustomPalette? = nil,
        now: Date = Date()
    ) throws -> EditorInterfaceUserTheme {
        let result = try loadMutableUserThemeCatalog().updating(
            id: id,
            name: name,
            palette: palette,
            now: now
        )
        try saveUserThemeCatalog(result.catalog)
        return result.theme
    }

    func deleteUserTheme(id: UUID) throws {
        try saveUserThemeCatalog(loadMutableUserThemeCatalog().deleting(id: id))
    }

    func removeSavedSettings() throws {
        if FileManager.default.fileExists(atPath: userThemeCatalogURL.path) {
            try FileManager.default.removeItem(at: userThemeCatalogURL)
        }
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
        if FileManager.default.fileExists(atPath: userThemeCatalogURL.path) {
            guard let data = try? Data(contentsOf: userThemeCatalogURL),
                  let document = try? JSONDecoder().decode(
                      EditorInterfaceUserThemeCatalogDocument.self,
                      from: data
                  ),
                  (try? document.validated()) != nil else {
                resolved.selectedUserThemeID = nil
                if let embeddedCustomTheme = resolved.customTheme,
                   (try? embeddedCustomTheme.validate(in: .bundled)) != nil {
                    return resolved.normalized
                }
                resolved.customTheme = nil
                if resolved.accentTheme == .custom {
                    resolved.accentTheme = .blue
                }
                return resolved.normalized
            }
            if let selectedID = resolved.selectedUserThemeID,
               let selected = document.theme(id: selectedID) {
                resolved.customTheme = selected.palette
                resolved.accentTheme = .custom
            } else if resolved.selectedUserThemeID != nil {
                resolved.selectedUserThemeID = nil
            }
            return resolved.normalized
        }
        if let legacyCustomTheme = loadLegacyCustomTheme() ?? resolved.customTheme,
           (try? legacyCustomTheme.validate(in: .bundled)) != nil {
            if let migrated = try? EditorInterfaceUserTheme(
                name: "My Theme",
                palette: legacyCustomTheme
            ),
               let catalog = try? EditorInterfaceUserThemeCatalogDocument(themes: [migrated]) {
                try? saveUserThemeCatalog(catalog)
                resolved.customTheme = migrated.palette
                resolved.selectedUserThemeID = migrated.id
                resolved.accentTheme = .custom
            }
            return resolved.normalized
        }
        resolved.customTheme = nil
        resolved.selectedUserThemeID = nil
        if resolved.accentTheme == .custom {
            resolved.accentTheme = .blue
        }
        return resolved.normalized
    }

    private func saveUserThemeSelection(
        _ settings: EditorInterfaceSettings
    ) throws -> EditorInterfaceSettings {
        guard settings.accentTheme == .custom, let customTheme = settings.customTheme else {
            return settings
        }
        var catalog = try loadMutableUserThemeCatalog()
        var resolvedSettings = settings
        if let selectedID = settings.selectedUserThemeID,
           let selected = catalog.theme(id: selectedID) {
            let updated = try catalog.updating(id: selected.id, palette: customTheme)
            catalog = updated.catalog
        } else if catalog.themes.isEmpty {
            let created = try catalog.inserting(name: "My Theme", palette: customTheme)
            catalog = created.catalog
            resolvedSettings.selectedUserThemeID = created.theme.id
        }
        try saveUserThemeCatalog(catalog)
        return resolvedSettings.normalized
    }

    private func loadMutableUserThemeCatalog() throws -> EditorInterfaceUserThemeCatalogDocument {
        guard FileManager.default.fileExists(atPath: userThemeCatalogURL.path) else {
            return .empty
        }
        guard let data = try? Data(contentsOf: userThemeCatalogURL),
              let document = try? JSONDecoder().decode(
                  EditorInterfaceUserThemeCatalogDocument.self,
                  from: data
              ),
              let validated = try? document.validated() else {
            throw EditorInterfaceUserThemeCatalogError.corruptPersistedCatalog
        }
        return validated
    }

    private func loadLegacyCustomTheme() -> EditorThemeCustomPalette? {
        guard let data = try? Data(contentsOf: customThemeCatalogURL),
              let document = try? JSONDecoder().decode(
                  EditorInterfaceCustomThemeCatalogDocument.self,
                  from: data
              ),
              let customTheme = try? document.validatedTheme() else {
            return nil
        }
        return customTheme
    }

    private static func defaultBaseDirectoryURL() -> URL {
        let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        return applicationSupport
            .appendingPathComponent("FINALiER", isDirectory: true)
            .appendingPathComponent("Settings", isDirectory: true)
    }
}
