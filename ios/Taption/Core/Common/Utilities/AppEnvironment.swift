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

    /// A sandbox receipt is what TestFlight installs *and* App Review sessions
    /// carry, so it must never open the internal surface in a shipping Release
    /// build on a device (owner 2026-11-16). The `TAPTION_TESTS_APP` test host
    /// and Simulator builds still honour it: every Simulator install carries a
    /// sandbox receipt, TestFlight/App Store never install on a Simulator, and
    /// the Release stack gate drives its UI test through the internal seams.
    nonisolated static var sandboxReceiptOpensInternalChannel: Bool {
        #if TAPTION_TESTS_APP || targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    nonisolated static func resolvedChannel(
        forcedAppChannel: AppChannel?,
        hasEmbeddedProvisioningProfile: Bool,
        hasTestFlightSandboxReceipt: Bool = false,
        buildConfiguration: AppBuildConfiguration = .current,
        sandboxReceiptOpensInternalChannel: Bool = AppEnvironment.sandboxReceiptOpensInternalChannel
    ) -> AppChannel {
        switch buildConfiguration {
        case .debug:
            return forcedAppChannel ?? .internalBuild
        case .release:
            let receiptOpensInternal = sandboxReceiptOpensInternalChannel && hasTestFlightSandboxReceipt
            return hasEmbeddedProvisioningProfile || receiptOpensInternal ? .internalBuild : .release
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
    // sandbox-receipt check above is unrelated; it now feeds channel detection
    // only in the `TAPTION_TESTS_APP` test host.

    /// HARD RELEASE CONTRACT: the internal/dev surface opens only for a DEBUG
    /// build, or for a Release build that still carries an embedded provisioning
    /// profile (development / ad hoc installs; App Store and TestFlight
    /// processing strips it). The channel is resolved once at launch from those
    /// install facts, not purely at compile time. A sandbox receipt no longer
    /// counts in a shipping build, and admin mode — the in-memory
    /// `adminModeOverride` flipped by a hidden quadrant-tap gesture — was removed
    /// wholesale (owner 2026-07-29), so an App Store or TestFlight install has no
    /// path into a dev surface.
    nonisolated var supportsInternalBuildControls: Bool {
        channel == .internalBuild
    }
}
