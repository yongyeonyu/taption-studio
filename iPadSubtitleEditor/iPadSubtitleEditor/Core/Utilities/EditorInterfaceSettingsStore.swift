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

    func load() -> EditorInterfaceSettings {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? decoder.decode(EditorInterfaceSettings.self, from: data) else {
            return EditorInterfaceSettings()
        }
        return decoded.normalized
    }

    func save(_ settings: EditorInterfaceSettings) {
        guard let data = try? encoder.encode(settings.normalized) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
