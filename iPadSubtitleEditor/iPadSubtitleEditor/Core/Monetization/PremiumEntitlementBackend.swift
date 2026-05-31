import Foundation

enum PremiumEntitlementBackendMode: String, Sendable {
    case localUnlock = "local_unlock"
    case storeKit = "storekit"
}

enum PremiumEntitlementBackend {
    private static let localPremiumUnlockKey = "premium.local_unlock_active"

    nonisolated static var currentMode: PremiumEntitlementBackendMode {
#if DEBUG
        if let rawValue = ProcessInfo.processInfo.environment["AISS_PREMIUM_BACKEND"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
           rawValue == PremiumEntitlementBackendMode.storeKit.rawValue {
            return .storeKit
        }
#endif
        return .localUnlock
    }

    nonisolated static func loadProduct() async -> RemoveAdsStoreKitProductLoadResult {
        switch currentMode {
        case .localUnlock:
            return RemoveAdsStoreKitProductLoadResult(
                status: .productLoaded,
                product: RemoveAdsProductPresentation(
                    productID: RemoveAdsStoreKitProduct.productID,
                    displayName: RemoveAdsStoreKitProduct.displayName,
                    description: "Unlock Premium on this device in the current build. A real App Store billing backend can replace this later.",
                    displayPrice: ""
                )
            )
        case .storeKit:
            return await RemoveAdsStoreKitClient().loadProduct()
        }
    }

    nonisolated static func purchase() async -> RemoveAdsStoreKitResult {
        switch currentMode {
        case .localUnlock:
            UserDefaults.standard.set(true, forKey: localPremiumUnlockKey)
            return RemoveAdsStoreKitResult(
                status: .purchased,
                productID: RemoveAdsStoreKitProduct.productID
            )
        case .storeKit:
            return await RemoveAdsStoreKitClient().purchaseRemoveAds()
        }
    }

    nonisolated static func restore() async -> RemoveAdsStoreKitResult {
        switch currentMode {
        case .localUnlock:
            return await currentEntitlement(restored: true)
        case .storeKit:
            return await RemoveAdsStoreKitClient().restoreRemoveAds()
        }
    }

    nonisolated static func currentEntitlement(restored: Bool = false) async -> RemoveAdsStoreKitResult {
        switch currentMode {
        case .localUnlock:
            if UserDefaults.standard.bool(forKey: localPremiumUnlockKey) {
                return RemoveAdsStoreKitResult(
                    status: restored ? .restored : .purchased,
                    productID: RemoveAdsStoreKitProduct.productID
                )
            }
            return RemoveAdsStoreKitResult(
                status: .notPurchased,
                productID: RemoveAdsStoreKitProduct.productID
            )
        case .storeKit:
            return await RemoveAdsStoreKitClient().currentEntitlement(restored: restored)
        }
    }

    nonisolated static func transactionUpdates() -> AsyncStream<RemoveAdsStoreKitResult> {
        switch currentMode {
        case .localUnlock:
            return AsyncStream { continuation in
                continuation.finish()
            }
        case .storeKit:
            return RemoveAdsStoreKitClient.transactionUpdateResults()
        }
    }
}
