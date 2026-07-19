import Foundation
import Testing
@testable import Taption

@MainActor
struct ProductFeatureAccessTests {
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

    @Test func releaseSurfaceKeepsInternalProductToolsHidden() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = nil
        let environment = AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"])
        let manager = ProductManager(appEnvironment: environment)

        #expect(manager.surfaceMode == .release)
        #expect(manager.featureAccessSnapshot.voiceTools == .hidden)
        #expect(manager.featureAccessSnapshot.finalCutProjectExport == .hidden)
        #expect(manager.featureAccessSnapshot.iconAlignment == .enabled)
    }

    @Test func explicitlyActivatedInternalBetaSurfaceEnablesProductTools() {
        defer { AppEnvironment.adminModeOverride = nil }
        AppEnvironment.adminModeOverride = true
        let environment = AppEnvironment(
            environment: [
                "AISS_APP_CHANNEL": "internal",
                "AISS_PRODUCT_SURFACE": "beta"
            ]
        )
        let manager = ProductManager(appEnvironment: environment)

        #expect(manager.surfaceMode == .beta)
        #expect(manager.featureAccessSnapshot.internalSettings == .enabled)
        #expect(manager.featureAccessSnapshot.voiceTools == .enabled)
        #expect(manager.featureAccessSnapshot.lumaTools == .enabled)
        #expect(manager.featureAccessSnapshot.iconAlignment == .enabled)
    }
}
