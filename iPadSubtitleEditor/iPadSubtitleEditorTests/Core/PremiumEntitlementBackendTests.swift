import Foundation
import Testing
@testable import iPadSubtitleEditor

struct PremiumEntitlementBackendTests {
    @Test func defaultBackendModeIsStoreKitForSharedReleasePurchases() {
        let resolved = PremiumEntitlementBackend.resolveMode(environment: [:])
        #expect(resolved == .storeKit)
    }

    @Test func debugEnvironmentCanStillForceLocalUnlockMode() {
        let resolved = PremiumEntitlementBackend.resolveMode(
            environment: ["AISS_PREMIUM_BACKEND": PremiumEntitlementBackendMode.localUnlock.rawValue]
        )
        #expect(resolved == .localUnlock)
    }

    @Test func localUnlockStaysActiveOnlyForMatchingInstalledBuild() {
        let isolated = isolatedDefaults()
        let defaults = isolated.defaults
        defer { clear(isolated) }

        PremiumEntitlementBackend.activateLocalUnlock(
            defaults: defaults,
            installFingerprint: "build-a"
        )

        let matching = PremiumEntitlementBackend.localUnlockEntitlement(
            defaults: defaults,
            installFingerprint: "build-a"
        )
        #expect(matching.status == .purchased)

        let mismatched = PremiumEntitlementBackend.localUnlockEntitlement(
            restored: true,
            defaults: defaults,
            installFingerprint: "build-b"
        )
        #expect(mismatched.status == .notPurchased)

        let afterInvalidation = PremiumEntitlementBackend.localUnlockEntitlement(
            defaults: defaults,
            installFingerprint: "build-a"
        )
        #expect(afterInvalidation.status == .notPurchased)
    }

    @Test func legacyBoolUnlockIsClearedSoNewDownloadsStartFree() {
        let isolated = isolatedDefaults()
        let defaults = isolated.defaults
        defer { clear(isolated) }

        defaults.set(true, forKey: PremiumEntitlementBackend.localPremiumUnlockKey)

        let result = PremiumEntitlementBackend.localUnlockEntitlement(
            defaults: defaults,
            installFingerprint: "fresh-build"
        )

        #expect(result.status == .notPurchased)
        #expect(defaults.object(forKey: PremiumEntitlementBackend.localPremiumUnlockKey) == nil)
    }

    @Test func installFingerprintIsNonEmptyAndConsistent() {
        let fingerprint1 = PremiumEntitlementBackend.currentInstallFingerprint()
        let fingerprint2 = PremiumEntitlementBackend.currentInstallFingerprint()
        #expect(!fingerprint1.isEmpty)
        #expect(fingerprint1 == fingerprint2)
        
        let parts = fingerprint1.split(separator: "|")
        #expect(parts.count == 3)
    }

    @Test func debugFallbackPurchaseUnlocksImmediatelyWhenStoreKitDoesNotComplete() {
        let isolated = isolatedDefaults()
        let defaults = isolated.defaults
        defer { clear(isolated) }

        let fallback = PremiumEntitlementBackend.debugFallbackPurchaseResultIfNeeded(
            RemoveAdsStoreKitResult(
                status: .failed,
                productID: RemoveAdsStoreKitProduct.productID,
                message: "Simulated StoreKit failure"
            ),
            defaults: defaults,
            installFingerprint: "debug-build"
        )

        #expect(fallback.status == .purchased)
        #expect(fallback.message.contains("Debug local unlock activated"))
        let stored = PremiumEntitlementBackend.localUnlockEntitlement(
            defaults: defaults,
            installFingerprint: "debug-build"
        )
        #expect(stored.status == .purchased)
    }

    @Test func debugFallbackEntitlementUsesStoredLocalUnlockWhenStoreKitSaysNotPurchased() {
        let isolated = isolatedDefaults()
        let defaults = isolated.defaults
        defer { clear(isolated) }

        PremiumEntitlementBackend.activateLocalUnlock(
            defaults: defaults,
            installFingerprint: "debug-build"
        )

        let restored = PremiumEntitlementBackend.debugFallbackEntitlementResultIfNeeded(
            RemoveAdsStoreKitResult(status: .notPurchased, productID: RemoveAdsStoreKitProduct.productID),
            restored: true,
            defaults: defaults,
            installFingerprint: "debug-build"
        )

        #expect(restored.status == .restored)
    }

    private func isolatedDefaults() -> (suiteName: String, defaults: UserDefaults) {
        let suiteName = "PremiumEntitlementBackendTests.\(UUID().uuidString)"
        return (suiteName, UserDefaults(suiteName: suiteName)!)
    }

    private func clear(_ isolated: (suiteName: String, defaults: UserDefaults)) {
        isolated.defaults.removePersistentDomain(forName: isolated.suiteName)
    }
}
