import Foundation

@MainActor
final class MonetizationManager {
    private enum StorageKey {
        static let accessMode = "internal.access_mode"
    }

    private let appEnvironment: AppEnvironment
    private let defaults: UserDefaults

    private(set) var accessMode: InternalAccessMode

    init(
        appEnvironment: AppEnvironment = .current,
        defaults: UserDefaults = .standard
    ) {
        self.appEnvironment = appEnvironment
        self.defaults = defaults
        if let forced = appEnvironment.launchArguments.forcedAccessMode {
            accessMode = forced
        } else if appEnvironment.isInternalBuild,
                  let stored = defaults.string(forKey: StorageKey.accessMode),
                  let restored = InternalAccessMode(rawValue: stored) {
            accessMode = restored
        } else {
            accessMode = Self.defaultAccessMode(for: appEnvironment)
        }
    }

    func updateAccessMode(_ mode: InternalAccessMode) {
        guard appEnvironment.isInternalBuild else { return }
        accessMode = mode
        defaults.set(mode.rawValue, forKey: StorageKey.accessMode)
    }

    func resetToChannelDefaults() {
        guard appEnvironment.isInternalBuild else { return }
        let defaultMode = Self.defaultAccessMode(for: appEnvironment)
        accessMode = defaultMode
        defaults.set(defaultMode.rawValue, forKey: StorageKey.accessMode)
    }

    func resolvedState(from baseState: MonetizationState) -> MonetizationState {
        guard appEnvironment.isInternalBuild else { return baseState }
        switch accessMode {
        case .free:
            return MonetizationState(
                removeAdsStatus: .inactive,
                source: .testOverride
            )
        case .paid:
            return MonetizationState(
                removeAdsStatus: .active,
                source: .testOverride
            )
        }
    }

    private static func defaultAccessMode(for appEnvironment: AppEnvironment) -> InternalAccessMode {
        appEnvironment.isInternalBuild ? .free : .paid
    }
}
