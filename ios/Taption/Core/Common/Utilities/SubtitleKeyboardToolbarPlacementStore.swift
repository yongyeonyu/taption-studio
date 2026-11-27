import Foundation

/// Per-device app setting for where the software-keyboard editing toolbar rests
/// (KBF1127A01). Never part of project data. `nil` means docked at home.
@MainActor
struct SubtitleKeyboardToolbarPlacementStore {
    static let defaultsKey = "editor.subtitleKeyboardToolbar.placement.v1"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> SubtitleKeyboardToolbarPlacement? {
        guard let data = defaults.data(forKey: Self.defaultsKey) else { return nil }
        return try? JSONDecoder().decode(SubtitleKeyboardToolbarPlacement.self, from: data)
    }

    func save(_ placement: SubtitleKeyboardToolbarPlacement?) {
        guard let placement, let data = try? JSONEncoder().encode(placement) else {
            defaults.removeObject(forKey: Self.defaultsKey)
            return
        }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
