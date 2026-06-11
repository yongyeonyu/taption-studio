import Foundation

enum AppChannel: String, Sendable {
    case release
    case internalBuild = "internal"
}

struct AppEnvironment: Equatable, Sendable {
    let channel: AppChannel
    let launchArguments: DebugLaunchArguments
    let environment: [String: String]

    nonisolated static var current: AppEnvironment {
        AppEnvironment(environment: ProcessInfo.processInfo.environment)
    }

    nonisolated init(environment: [String: String]) {
        self.environment = environment
        let launchArguments = DebugLaunchArguments(environment: environment)
        self.launchArguments = launchArguments

        #if DEBUG
        channel = launchArguments.forcedAppChannel ?? .internalBuild
        #else
        let isInternal: Bool
        if let receiptURL = Bundle.main.appStoreReceiptURL, receiptURL.lastPathComponent == "sandboxReceipt" {
            isInternal = true
        } else if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil {
            isInternal = true
        } else {
            isInternal = false
        }

        if isInternal {
            channel = launchArguments.forcedAppChannel ?? .internalBuild
        } else {
            channel = .release
        }
        #endif
    }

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

    nonisolated var isInternalBuild: Bool {
        return Self.adminModeOverride ?? false
    }

    nonisolated var supportsInternalBuildControls: Bool {
        channel == .internalBuild
    }
}
