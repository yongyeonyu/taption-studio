import Foundation

/// Persists the user's named subtitle-style presets as a JSON array on disk,
/// alongside the single `user_style.json` written by
/// `SubtitleStyleUserSettingsStore`. Value-typed and synchronous like the other
/// style/library stores; corrupt or missing files fall back to an empty library.
struct SubtitleStylePresetStore: Sendable {
    let baseDirectoryURL: URL
    let presetsURL: URL

    init(baseDirectoryURL: URL? = nil) {
        let resolvedBaseDirectoryURL = baseDirectoryURL ?? Self.defaultBaseDirectoryURL()
        self.baseDirectoryURL = resolvedBaseDirectoryURL
        self.presetsURL = resolvedBaseDirectoryURL.appendingPathComponent("style_presets.json")
    }

    /// Shared instance used by the style panel, mirroring
    /// `SpeakerAvatarCatalog.sharedStore` for avatars and custom fonts.
    static let shared = SubtitleStylePresetStore()

    var hasSavedPresets: Bool {
        FileManager.default.fileExists(atPath: presetsURL.path)
    }

    func load() -> SubtitleStylePresetLibrary {
        guard hasSavedPresets else {
            return .empty
        }
        do {
            let data = try Data(contentsOf: presetsURL)
            let decoded = try JSONDecoder().decode([SubtitleStylePreset].self, from: data)
            return SubtitleStylePresetLibrary(presets: decoded)
        } catch {
            return .empty
        }
    }

    func save(_ library: SubtitleStylePresetLibrary) throws {
        try FileManager.default.createDirectory(at: baseDirectoryURL, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(library.presets)
        try data.write(to: presetsURL, options: .atomic)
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
