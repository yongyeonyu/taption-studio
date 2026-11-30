import Foundation

/// Per-project opt-in for external AI (`FEAT-028`, owner decision
/// 2026-11-25). Off by default for every project. Stored on this device in app
/// preferences keyed by project ID, never in the `.finalier` package, so a
/// project shared to another device or person arrives without consent.
/// Holds no subtitle text and no credential.
nonisolated protocol ExternalAIConsentStoring: Sendable {
    func isConsentGranted(projectID: UUID) -> Bool
    func setConsent(_ granted: Bool, projectID: UUID)
}

nonisolated final class ExternalAIUserDefaultsConsentStore: ExternalAIConsentStoring, @unchecked Sendable {
    static let defaultsKey = "finalier.externalAI.projectConsent.v1"

    // `UserDefaults` is thread-safe; the lock keeps read-modify-write atomic.
    private let defaults: UserDefaults
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func isConsentGranted(projectID: UUID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return grantedProjectIDs().contains(projectID.uuidString)
    }

    func setConsent(_ granted: Bool, projectID: UUID) {
        lock.lock()
        defer { lock.unlock() }
        var ids = grantedProjectIDs()
        if granted {
            ids.insert(projectID.uuidString)
        } else {
            ids.remove(projectID.uuidString)
        }
        if ids.isEmpty {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else {
            defaults.set(ids.sorted(), forKey: Self.defaultsKey)
        }
    }

    private func grantedProjectIDs() -> Set<String> {
        Set(defaults.stringArray(forKey: Self.defaultsKey) ?? [])
    }
}
