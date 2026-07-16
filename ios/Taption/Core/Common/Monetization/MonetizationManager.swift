import Foundation

@MainActor
final class MonetizationManager {
    private enum StorageKey {
        static let accessMode = "internal.access_mode"
    }

    private let appEnvironment: AppEnvironment
    private let defaults: UserDefaults

    var accessMode: InternalAccessMode {
        guard appEnvironment.isInternalBuild else {
            return .paid
        }
        if let forced = appEnvironment.launchArguments.forcedAccessMode {
            return forced
        }
        if let stored = defaults.string(forKey: StorageKey.accessMode),
           let restored = InternalAccessMode(rawValue: stored) {
            return restored
        }
        return .free
    }

    init(
        appEnvironment: AppEnvironment = .current,
        defaults: UserDefaults = .standard
    ) {
        self.appEnvironment = appEnvironment
        self.defaults = defaults
    }

    func updateAccessMode(_ mode: InternalAccessMode) {
        guard appEnvironment.isInternalBuild else { return }
        defaults.set(mode.rawValue, forKey: StorageKey.accessMode)
    }

    func resetToChannelDefaults() {
        defaults.removeObject(forKey: StorageKey.accessMode)
        defaults.removeObject(forKey: PremiumEntitlementBackend.localPremiumUnlockKey)
    }

    // The paid-upfront app has no ads and no purchases, so every runtime state
    // is fully entitled. The internal `accessMode` toggle is retained only as a
    // diagnostic surface and no longer affects entitlement.
    func resolvedState(from baseState: MonetizationState) -> MonetizationState {
        _ = baseState
        return .entitled
    }
}
