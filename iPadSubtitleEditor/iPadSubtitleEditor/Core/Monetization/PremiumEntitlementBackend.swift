import Foundation

enum PremiumEntitlementBackendMode: String, Sendable {
    case localUnlock = "local_unlock"
    case storeKit = "storekit"
}

enum PremiumEntitlementBackend {
    nonisolated static let localPremiumUnlockKey = "premium.local_unlock_active"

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
            activateLocalUnlock()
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
            return localUnlockEntitlement(restored: restored)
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

    nonisolated static func currentInstallFingerprint(
        bundle: Bundle = .main,
        fileManager: FileManager = .default
    ) -> String {
        let bundleIdentifier = bundle.bundleIdentifier ?? "unknown.bundle"
        let shortVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let buildVersion = bundle.object(forInfoDictionaryKey: kCFBundleVersionKey as String) as? String ?? "0"
        return [
            bundleIdentifier,
            shortVersion,
            buildVersion
        ].joined(separator: "|")
    }

    nonisolated static func activateLocalUnlock(
        defaults: UserDefaults = .standard,
        installFingerprint: String = currentInstallFingerprint()
    ) {
        defaults.set(installFingerprint, forKey: localPremiumUnlockKey)
    }

    nonisolated static func localUnlockEntitlement(
        restored: Bool = false,
        defaults: UserDefaults = .standard,
        installFingerprint: String = currentInstallFingerprint()
    ) -> RemoveAdsStoreKitResult {
        if let storedFingerprint = defaults.string(forKey: localPremiumUnlockKey),
           !storedFingerprint.isEmpty {
            if storedFingerprint == installFingerprint {
                return RemoveAdsStoreKitResult(
                    status: restored ? .restored : .purchased,
                    productID: RemoveAdsStoreKitProduct.productID
                )
            }
            defaults.removeObject(forKey: localPremiumUnlockKey)
        } else if defaults.object(forKey: localPremiumUnlockKey) != nil {
            // Clear the older bool-based local unlock so newly downloaded builds start free.
            defaults.removeObject(forKey: localPremiumUnlockKey)
        }

        return RemoveAdsStoreKitResult(
            status: .notPurchased,
            productID: RemoveAdsStoreKitProduct.productID
        )
    }
}
