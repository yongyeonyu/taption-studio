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
#if DEBUG
        channel = launchArguments.forcedAppChannel ?? .internalBuild
#else
        channel = .release
#endif
    }

    var isInternalBuild: Bool {
        channel == .internalBuild
    }
}
