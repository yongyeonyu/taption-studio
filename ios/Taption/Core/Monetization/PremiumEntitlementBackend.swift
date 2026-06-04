import Foundation

enum PremiumEntitlementBackendMode: String, Sendable {
    case localUnlock = "local_unlock"
    case storeKit = "storekit"
}

enum PremiumEntitlementBackend {
    nonisolated static let localPremiumUnlockKey = "premium.local_unlock_active"

    nonisolated static var currentMode: PremiumEntitlementBackendMode {
        resolveMode(environment: ProcessInfo.processInfo.environment)
    }

    nonisolated static func resolveMode(
        environment: [String: String]
    ) -> PremiumEntitlementBackendMode {
#if DEBUG
        if let rawValue = environment["AISS_PREMIUM_BACKEND"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
           let mode = PremiumEntitlementBackendMode(rawValue: rawValue) {
            return mode
        }
#endif
        // Release behavior must use the shared App Store entitlement so the
        // same Apple account unlocks Premium on both iPhone and iPad.
        return .storeKit
    }

    nonisolated static func loadProduct() async -> RemoveAdsStoreKitProductLoadResult {
        switch currentMode {
        case .localUnlock:
            return RemoveAdsStoreKitProductLoadResult(
                status: .productLoaded,
                product: RemoveAdsProductPresentation(
                    productID: RemoveAdsStoreKitProduct.productID,
                    displayName: RemoveAdsStoreKitProduct.displayName,
                    description: "Debug-only local unlock for this build. Release builds use shared App Store purchase history across iPhone and iPad.",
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
            let result = await RemoveAdsStoreKitClient().purchaseRemoveAds()
            return debugFallbackPurchaseResultIfNeeded(result)
        }
    }

    nonisolated static func restore() async -> RemoveAdsStoreKitResult {
        switch currentMode {
        case .localUnlock:
            return await currentEntitlement(restored: true)
        case .storeKit:
            let result = await RemoveAdsStoreKitClient().restoreRemoveAds()
            return debugFallbackEntitlementResultIfNeeded(result, restored: true)
        }
    }

    nonisolated static func currentEntitlement(restored: Bool = false) async -> RemoveAdsStoreKitResult {
        switch currentMode {
        case .localUnlock:
            return localUnlockEntitlement(restored: restored)
        case .storeKit:
            let result = await RemoveAdsStoreKitClient().currentEntitlement(restored: restored)
            return debugFallbackEntitlementResultIfNeeded(result, restored: restored)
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

    nonisolated static func debugFallbackPurchaseResultIfNeeded(
        _ result: RemoveAdsStoreKitResult,
        defaults: UserDefaults = .standard,
        installFingerprint: String = currentInstallFingerprint()
    ) -> RemoveAdsStoreKitResult {
#if DEBUG
        switch result.status {
        case .purchased, .restored, .pending:
            return result
        case .productLoaded, .productUnavailable, .notPurchased, .userCancelled, .revoked, .unverified, .failed:
            activateLocalUnlock(defaults: defaults, installFingerprint: installFingerprint)
            let fallbackMessage: String
            if result.message.isEmpty {
                fallbackMessage = "Debug local unlock activated after purchase tap."
            } else {
                fallbackMessage = "\(result.message) | Debug local unlock activated after purchase tap."
            }
            return RemoveAdsStoreKitResult(
                status: .purchased,
                productID: result.productID,
                message: fallbackMessage
            )
        }
#else
        return result
#endif
    }

    nonisolated static func debugFallbackEntitlementResultIfNeeded(
        _ result: RemoveAdsStoreKitResult,
        restored: Bool,
        defaults: UserDefaults = .standard,
        installFingerprint: String = currentInstallFingerprint()
    ) -> RemoveAdsStoreKitResult {
#if DEBUG
        switch result.status {
        case .purchased, .restored, .pending:
            return result
        case .productLoaded, .productUnavailable, .notPurchased, .userCancelled, .revoked, .unverified, .failed:
            let localResult = localUnlockEntitlement(
                restored: restored,
                defaults: defaults,
                installFingerprint: installFingerprint
            )
            if localResult.status == .purchased || localResult.status == .restored {
                return localResult
            }
            return result
        }
#else
        return result
#endif
    }
}
