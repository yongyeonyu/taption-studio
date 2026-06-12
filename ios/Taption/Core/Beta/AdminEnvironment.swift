import Foundation

extension AppEnvironment {
    nonisolated private static let lock = NSLock()
    nonisolated(unsafe) private static var _adminModeOverride: Bool? = nil

    nonisolated public static var adminModeOverride: Bool? {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _adminModeOverride
        }
        set {
            lock.lock()
            defer { lock.unlock() }
            _adminModeOverride = newValue
        }
    }
}
