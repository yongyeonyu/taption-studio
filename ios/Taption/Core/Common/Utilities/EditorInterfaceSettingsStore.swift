import Foundation

struct EditorInterfaceSettingsStore {
    private let defaults: UserDefaults
    private let storageKey: String
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "editor_interface_settings"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    var hasSavedSettings: Bool {
        defaults.data(forKey: storageKey) != nil
    }

    func load(defaultSettings: EditorInterfaceSettings = EditorInterfaceSettings()) -> EditorInterfaceSettings {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? decoder.decode(EditorInterfaceSettings.self, from: data) else {
            return defaultSettings.normalized
        }
        return decoded.normalized
    }

    func loadOrCreate(defaultSettings: EditorInterfaceSettings) -> EditorInterfaceSettings {
        guard hasSavedSettings else {
            let normalized = defaultSettings.normalized
            save(normalized)
            return normalized
        }
        return load(defaultSettings: defaultSettings)
    }

    func save(_ settings: EditorInterfaceSettings) {
        guard let data = try? encoder.encode(settings.normalized) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
