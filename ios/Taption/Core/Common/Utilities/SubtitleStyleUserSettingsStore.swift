import Foundation

struct SubtitleStyleUserSettingsStore: Sendable {
    let baseDirectoryURL: URL
    let settingsURL: URL
    let recentSettingsURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.settingsURL = resolvedBaseDirectoryURL.appendingPathComponent("user_style.json")
        self.recentSettingsURL = resolvedBaseDirectoryURL.appendingPathComponent("recent_style.json")
    }

    var hasSavedSettings: Bool {
        FileManager.default.fileExists(atPath: settingsURL.path)
    }

    func load(defaultSettings: SubtitleStyleSettings = .desktopDefault) -> SubtitleStyleSettings {
        load(at: settingsURL) ?? load(at: recentSettingsURL) ?? defaultSettings.normalized
    }

    func save(_ settings: SubtitleStyleSettings) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings.normalized)
        try data.write(to: settingsURL, options: .atomic)
    }

    func saveRecent(_ settings: SubtitleStyleSettings) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(settings.normalized).write(to: recentSettingsURL, options: .atomic)
    }

    func resetToFactory() throws {
        if FileManager.default.fileExists(atPath: settingsURL.path) {
            try FileManager.default.removeItem(at: settingsURL)
        }
        try saveRecent(.desktopDefault)
    }

    private func load(at url: URL) -> SubtitleStyleSettings? {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(SubtitleStyleSettings.self, from: data) else {
            return nil
        }
        return decoded.normalized
    }

    private static func defaultBaseDirectoryURL() -> URL {
        let applicationSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? FileManager.default.temporaryDirectory
        return applicationSupport
            .appendingPathComponent("Taption", isDirectory: true)
            .appendingPathComponent("SubtitleStyle", isDirectory: true)
    }
}
