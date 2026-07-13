import Foundation
import Testing
@testable import Taption

@MainActor
struct FeatureAccessResolverTests {
    @Test func appEnvironmentReleaseChannelUsesInternalDistributionProofOnly() {
        #expect(
            AppEnvironment.resolvedChannel(
                forcedAppChannel: .internalBuild,
                hasEmbeddedProvisioningProfile: false,
                hasTestFlightSandboxReceipt: false,
                buildConfiguration: .release
            ) == .release
        )
        #expect(
            AppEnvironment.resolvedChannel(
                forcedAppChannel: nil,
                hasEmbeddedProvisioningProfile: true,
                hasTestFlightSandboxReceipt: false,
                buildConfiguration: .release
            ) == .internalBuild
        )
        #expect(
            AppEnvironment.resolvedChannel(
                forcedAppChannel: nil,
                hasEmbeddedProvisioningProfile: false,
                hasTestFlightSandboxReceipt: true,
                buildConfiguration: .release
            ) == .internalBuild
        )
    }

    @Test func appEnvironmentDebugChannelKeepsExplicitOverride() {
        #expect(
            AppEnvironment.resolvedChannel(
                forcedAppChannel: .release,
                hasEmbeddedProvisioningProfile: false,
                buildConfiguration: .debug
            ) == .release
        )
        #expect(
            AppEnvironment.resolvedChannel(
                forcedAppChannel: nil,
                hasEmbeddedProvisioningProfile: false,
                buildConfiguration: .debug
            ) == .internalBuild
        )
    }

    @Test func appEnvironmentRecognizesSandboxReceiptURLBeforeReceiptFileExists() {
        #expect(
            AppEnvironment.isTestFlightSandboxReceiptURL(
                URL(fileURLWithPath: "/private/app/StoreKit/sandboxReceipt")
            )
        )
        #expect(
            !AppEnvironment.isTestFlightSandboxReceiptURL(
                URL(fileURLWithPath: "/private/app/StoreKit/receipt")
            )
        )
        #expect(!AppEnvironment.isTestFlightSandboxReceiptURL(nil))
    }

    @Test func whenFeatureIsNotVisibleThenAccessStateIsHidden() {
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        // Release channel has default ProductSurfaceMode = .release, meaning voiceTools is not visible.
        
        let freeState = MonetizationState(removeAdsStatus: .inactive, source: .testOverride)
        let resolved = FeatureAccessResolver.resolve(.voiceTools, productManager: productManager, monetizationState: freeState)
        
        #expect(resolved == .hidden)
    }

    @Test func internalSettingsRequiresExplicitAdminActivation() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = nil
        let internalEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let internalProductManager = ProductManager(appEnvironment: internalEnv, defaults: UserDefaults.standard)

        #expect(!internalEnv.isInternalBuild)
        #expect(internalEnv.supportsInternalBuildControls)
        #expect(!internalProductManager.isFeatureVisible(.internalSettings))

        AppEnvironment.adminModeOverride = true
        #expect(internalEnv.isInternalBuild)
        #expect(internalProductManager.isFeatureVisible(.internalSettings))

        let releaseEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"])
        let releaseProductManager = ProductManager(appEnvironment: releaseEnv, defaults: UserDefaults.standard)
        #expect(!releaseEnv.isInternalBuild)
        #expect(!releaseProductManager.isFeatureVisible(.internalSettings))
    }

    @Test func whenFeatureIsVisibleAndAdsRemovedThenAccessStateIsEnabled() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        // Admin mode must be explicitly activated before the internal beta surface is visible.
        
        let paidState = MonetizationState(removeAdsStatus: .active, source: .testOverride)
        let resolved = FeatureAccessResolver.resolve(.voiceTools, productManager: productManager, monetizationState: paidState)
        
        #expect(resolved == .enabled)
    }

    @Test func whenFeatureIsVisibleAndAdsActiveThenAccessStateIsUpsell() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        
        let freeState = MonetizationState(removeAdsStatus: .inactive, source: .testOverride)
        let resolved = FeatureAccessResolver.resolve(.voiceTools, productManager: productManager, monetizationState: freeState)
        
        #expect(resolved == .upsell)
    }

    @Test func snapshotCorrectlyBindsAllFeatures() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        let freeState = MonetizationState(removeAdsStatus: .inactive, source: .testOverride)
        
        let snapshot = FeatureAccessResolver.snapshot(productManager: productManager, monetizationState: freeState)
        
        #expect(snapshot.voiceTools == .upsell)
        #expect(snapshot.lumaTools == .upsell)
        #expect(snapshot.iconAlignment == .enabled)
    }
}
