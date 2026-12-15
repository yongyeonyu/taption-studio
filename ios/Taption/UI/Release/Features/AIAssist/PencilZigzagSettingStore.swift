import Combine
import Foundation

/// Negative-check switch for ZIGZAG1215 (`ZIGZAG1130` Phase 3 Step 2):
/// `false` disables Pencil zigzag stroke capture and emission.
nonisolated enum PencilZigzagCapturePolicy {
    static let isEnabled = true
}

/// Device-local opt-in setting for Apple Pencil zigzag stroke capture
/// (`ZIGZAG1130`, `ZIGZAG1215`). Defaults to `false` (off) until the owner
/// finalizes the default Pencil zigzag action (`D7`). Never persisted inside
/// `.finalier` project packages.
@MainActor
final class PencilZigzagSettingStore: ObservableObject {
    static let defaultsKey = "finalier.pencil.zigzagCaptureEnabled"
    static let shared = PencilZigzagSettingStore()

    @Published var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: key)
        }
    }

    private let defaults: UserDefaults
    private let key: String

    init(
        defaults: UserDefaults = .standard,
        key: String = PencilZigzagSettingStore.defaultsKey
    ) {
        self.defaults = defaults
        self.key = key
        self.isEnabled = defaults.object(forKey: key) as? Bool ?? false
    }
}
