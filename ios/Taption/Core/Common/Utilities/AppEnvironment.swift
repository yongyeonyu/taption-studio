import Foundation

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

    // `hasVerifiedTestFlightAppTransaction()` lived here: an async StoreKit
    // `AppTransaction` probe whose only consumer was the runtime path that
    // opened the STT2 auto-caption slot for verified TestFlight installs. STT2
    // now ships to everyone (paid app, no gating — owner 2026-07-29), so the
    // probe had no callers left and was removed with it. The synchronous
    // sandbox-receipt check above is unrelated and still drives channel
    // detection.

    /// HARD RELEASE CONTRACT: the only thing that can open an internal/dev surface
    /// is the *build channel*, which is fixed at compile time. Admin mode — the
    /// in-memory `adminModeOverride` flipped by a hidden quadrant-tap gesture — was
    /// removed wholesale (owner 2026-07-29). There is deliberately no runtime
    /// switch left, so an App Store build has no path into a dev surface at all.
    nonisolated var supportsInternalBuildControls: Bool {
        channel == .internalBuild
    }
}
