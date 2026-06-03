import Foundation

enum PaymentManager {
    nonisolated static var currentMode: PremiumEntitlementBackendMode {
        PremiumEntitlementBackend.currentMode
    }

    nonisolated static func loadProduct() async -> RemoveAdsStoreKitProductLoadResult {
        await PremiumEntitlementBackend.loadProduct()
    }

    nonisolated static func purchase() async -> RemoveAdsStoreKitResult {
        await PremiumEntitlementBackend.purchase()
    }

    nonisolated static func restoreCurrentEntitlement() async -> RemoveAdsStoreKitResult {
        await PremiumEntitlementBackend.currentEntitlement(restored: true)
    }

    nonisolated static func restorePurchase() async -> RemoveAdsStoreKitResult {
        await PremiumEntitlementBackend.restore()
    }

    nonisolated static func transactionUpdates() -> AsyncStream<RemoveAdsStoreKitResult> {
        PremiumEntitlementBackend.transactionUpdates()
    }
}
