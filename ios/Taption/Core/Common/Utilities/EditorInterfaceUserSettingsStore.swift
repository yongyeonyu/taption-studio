import Foundation

struct EditorInterfaceUserSettingsStore: Sendable {
    let baseDirectoryURL: URL
    let settingsURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.settingsURL = resolvedBaseDirectoryURL.appendingPathComponent("user_settings.json")
    }

    var hasSavedSettings: Bool {
        FileManager.default.fileExists(atPath: settingsURL.path)
    }

    func loadSavedSettings() -> EditorInterfaceSettings? {
        guard hasSavedSettings else { return nil }
        do {
            let data = try Data(contentsOf: settingsURL)
            let decoded = try JSONDecoder().decode(EditorInterfaceSettings.self, from: data)
            return decoded.normalized
        } catch {
            return nil
        }
    }

    func load(defaultSettings: EditorInterfaceSettings = .factoryDefault) -> EditorInterfaceSettings {
        loadSavedSettings() ?? defaultSettings.normalized
    }

    func save(_ settings: EditorInterfaceSettings) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings.normalized)
        try data.write(to: settingsURL, options: .atomic)
    }

    func removeSavedSettings() throws {
        guard hasSavedSettings else { return }
        try FileManager.default.removeItem(at: settingsURL)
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
