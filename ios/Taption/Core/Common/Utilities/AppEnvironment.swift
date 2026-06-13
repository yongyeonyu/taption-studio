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



    nonisolated var isInternalBuild: Bool {
        // HARD RELEASE CONTRACT: admin mode is disabled by default on every app launch.
        // Never use `channel == .internalBuild` as an admin fallback. The internal
        // channel only permits the secret activation path; visible Admin Mode UI
        // requires an explicit in-memory `adminModeOverride == true`. App Store /
        // release builds must stay non-admin even if this override is set by mistake.
        channel == .internalBuild && (Self.adminModeOverride ?? false)
    }

    nonisolated var supportsInternalBuildControls: Bool {
        channel == .internalBuild
    }
}
