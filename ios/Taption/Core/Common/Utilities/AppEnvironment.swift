import Foundation
import StoreKit

enum AppChannel: String, Sendable {
    case release
    case internalBuild = "internal"
}

enum AppBuildConfiguration: Sendable {
    case debug
    case release

    nonisolated static var current: AppBuildConfiguration {
        #if DEBUG
        return .debug
        #else
        return .release
        #endif
    }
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

        channel = Self.resolvedChannel(
            forcedAppChannel: launchArguments.forcedAppChannel,
            hasEmbeddedProvisioningProfile: Self.hasEmbeddedProvisioningProfile(),
            hasTestFlightSandboxReceipt: Self.hasTestFlightSandboxReceipt()
        )
    }

    nonisolated static func resolvedChannel(
        forcedAppChannel: AppChannel?,
        hasEmbeddedProvisioningProfile: Bool,
        hasTestFlightSandboxReceipt: Bool = false,
        buildConfiguration: AppBuildConfiguration = .current
    ) -> AppChannel {
        switch buildConfiguration {
        case .debug:
            return forcedAppChannel ?? .internalBuild
        case .release:
            return hasEmbeddedProvisioningProfile || hasTestFlightSandboxReceipt ? .internalBuild : .release
        }
    }

    private nonisolated static func hasEmbeddedProvisioningProfile(
        bundle: Bundle = .main
    ) -> Bool {
        bundle.path(forResource: "embedded", ofType: "mobileprovision") != nil
    }

    private nonisolated static func hasTestFlightSandboxReceipt(
        bundle: Bundle = .main
    ) -> Bool {
        isTestFlightSandboxReceiptURL(receiptURL(for: bundle))
    }

    /// `Bundle.appStoreReceiptURL` is deprecated on iOS 18, but the synchronous
    /// launch-channel check still needs its path while verified AppTransaction
    /// is resolved asynchronously. Invoke the same Foundation selector without
    /// statically binding the deprecated SDK symbol.
    private nonisolated static func receiptURL(for bundle: Bundle) -> URL? {
        let selector = NSSelectorFromString("appStoreReceiptURL")
        guard bundle.responds(to: selector) else { return nil }
        return bundle.perform(selector)?.takeUnretainedValue() as? URL
    }

    nonisolated static func isTestFlightSandboxReceiptURL(_ url: URL?) -> Bool {
        url?.lastPathComponent == "sandboxReceipt"
    }

    nonisolated static func hasVerifiedTestFlightAppTransaction() async -> Bool {
        do {
            switch try await AppTransaction.shared {
            case .verified(let transaction):
                return transaction.environment == .sandbox
            case .unverified:
                return false
            }
        } catch {
            return false
        }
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
