import Foundation

enum AppChannel: String, Sendable {
    case release
    case internalBuild = "internal"
}

struct AppEnvironment: Equatable, Sendable {
    let channel: AppChannel
    let launchArguments: DebugLaunchArguments

    nonisolated static var current: AppEnvironment {
        AppEnvironment(environment: ProcessInfo.processInfo.environment)
    }

    init(environment: [String: String]) {
        let launchArguments = DebugLaunchArguments(environment: environment)
        self.launchArguments = launchArguments
        
        let isInternal: Bool
        #if DEBUG
        isInternal = true
        #else
        if let receiptURL = Bundle.main.appStoreReceiptURL, receiptURL.lastPathComponent == "sandboxReceipt" {
            isInternal = true
        } else if Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") != nil {
            isInternal = true
        } else {
            isInternal = false
        }
        #endif

        if isInternal {
            channel = launchArguments.forcedAppChannel ?? .internalBuild
        } else {
            channel = .release
        }
    }

    var isInternalBuild: Bool {
        channel == .internalBuild
    }
}
