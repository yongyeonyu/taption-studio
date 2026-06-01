import Foundation
import StoreKit

enum RemoveAdsStoreKitProduct {
    nonisolated static let productID = "com.soseolgayumossi.easycaption.removeads"
    nonisolated static let referenceName = "remove_ads"
    nonisolated static let displayName = "Premium"
    nonisolated static let storeKitConfigurationPath = "iPadSubtitleEditor/Resources/StoreKit/RemoveAds.storekit"
}

struct RemoveAdsProductPresentation: Equatable, Codable, Sendable {
    let productID: String
    let displayName: String
    let description: String
    let displayPrice: String

    nonisolated static let unavailable = RemoveAdsProductPresentation(
        productID: RemoveAdsStoreKitProduct.productID,
        displayName: RemoveAdsStoreKitProduct.displayName,
        description: "Unlock Premium tools and share the same purchase across your iPhone and iPad with the same Apple account.",
        displayPrice: ""
    )
}

enum RemoveAdsStoreKitStatus: String, Codable, CaseIterable, Sendable {
    case productLoaded = "product_loaded"
    case productUnavailable = "product_unavailable"
    case purchased
    case restored
    case notPurchased = "not_purchased"
    case pending
    case userCancelled = "user_cancelled"
    case revoked
    case unverified
    case failed

    nonisolated var entitlementStatus: MonetizationEntitlementStatus {
        switch self {
        case .purchased, .restored:
            return .active
        case .pending:
            return .pending
        case .revoked:
            return .revoked
        case .productLoaded, .productUnavailable, .notPurchased, .userCancelled, .unverified, .failed:
            return .inactive
        }
    }

    nonisolated var source: MonetizationStateSource {
        switch self {
        case .restored:
            return .restoredPurchase
        case .productLoaded, .productUnavailable, .notPurchased, .userCancelled, .failed:
            return .defaultFree
        case .purchased, .pending, .revoked, .unverified:
            return .storeKit
        }
    }
}

struct RemoveAdsStoreKitResult: Equatable, Codable, Sendable {
    let status: RemoveAdsStoreKitStatus
    let productID: String
    let message: String

    nonisolated init(
        status: RemoveAdsStoreKitStatus,
        productID: String = RemoveAdsStoreKitProduct.productID,
        message: String = ""
    ) {
        self.status = status
        self.productID = productID
        self.message = message
    }

    nonisolated var monetizationState: MonetizationState {
        MonetizationState(
            removeAdsStatus: status.entitlementStatus,
            source: status.source
        )
    }
}

struct RemoveAdsStoreKitProductLoadResult: Equatable, Codable, Sendable {
    let status: RemoveAdsStoreKitStatus
    let product: RemoveAdsProductPresentation
    let message: String

    nonisolated init(
        status: RemoveAdsStoreKitStatus,
        product: RemoveAdsProductPresentation = .unavailable,
        message: String = ""
    ) {
        self.status = status
        self.product = product
        self.message = message
    }
}

actor RemoveAdsStoreKitClient {
    private let productID: String

    init(productID: String = RemoveAdsStoreKitProduct.productID) {
        self.productID = productID
    }

    func loadProduct() async -> RemoveAdsStoreKitProductLoadResult {
        do {
            guard let product = try await removeAdsProduct() else {
                return RemoveAdsStoreKitProductLoadResult(
                    status: .productUnavailable,
                    message: "Product not found."
                )
            }

            return RemoveAdsStoreKitProductLoadResult(
                status: .productLoaded,
                product: RemoveAdsProductPresentation(
                    productID: product.id,
                    displayName: product.displayName,
                    description: product.description,
                    displayPrice: product.displayPrice
                )
            )
        } catch {
            return RemoveAdsStoreKitProductLoadResult(
                status: .failed,
                message: error.localizedDescription
            )
        }
    }

    func purchaseRemoveAds() async -> RemoveAdsStoreKitResult {
        do {
            guard let product = try await removeAdsProduct() else {
                return RemoveAdsStoreKitResult(
                    status: .productUnavailable,
                    productID: productID,
                    message: "Product not found."
                )
            }

            let purchaseResult = try await product.purchase()
            switch purchaseResult {
            case .success(let verificationResult):
                switch verificationResult {
                case .verified(let transaction):
                    guard transaction.productID == productID else {
                        return RemoveAdsStoreKitResult(
                            status: .failed,
                            productID: productID,
                            message: "Unexpected product transaction."
                        )
                    }
                    await transaction.finish()
                    return RemoveAdsStoreKitResult(status: .purchased, productID: productID)
                case .unverified:
                    return RemoveAdsStoreKitResult(
                        status: .unverified,
                        productID: productID,
                        message: "Transaction verification failed."
                    )
                }
            case .pending:
                return RemoveAdsStoreKitResult(status: .pending, productID: productID)
            case .userCancelled:
                return RemoveAdsStoreKitResult(status: .userCancelled, productID: productID)
            @unknown default:
                return RemoveAdsStoreKitResult(
                    status: .failed,
                    productID: productID,
                    message: "Unknown purchase result."
                )
            }
        } catch {
            return RemoveAdsStoreKitResult(
                status: .failed,
                productID: productID,
                message: error.localizedDescription
            )
        }
    }

    func restoreRemoveAds() async -> RemoveAdsStoreKitResult {
        do {
            try await AppStore.sync()
            return await currentEntitlement(restored: true)
        } catch {
            return RemoveAdsStoreKitResult(
                status: .failed,
                productID: productID,
                message: error.localizedDescription
            )
        }
    }

    func currentEntitlement(restored: Bool = false) async -> RemoveAdsStoreKitResult {
        for await verificationResult in Transaction.currentEntitlements {
            switch verificationResult {
            case .verified(let transaction):
                guard transaction.productID == productID else { continue }
                if transaction.revocationDate != nil {
                    return RemoveAdsStoreKitResult(status: .revoked, productID: productID)
                }
                return RemoveAdsStoreKitResult(
                    status: restored ? .restored : .purchased,
                    productID: productID
                )
            case .unverified(let transaction, _):
                guard transaction.productID == productID else { continue }
                return RemoveAdsStoreKitResult(
                    status: .unverified,
                    productID: productID,
                    message: "Entitlement verification failed."
                )
            }
        }

        return RemoveAdsStoreKitResult(status: .notPurchased, productID: productID)
    }

    private func removeAdsProduct() async throws -> Product? {
        let products = try await Product.products(for: [productID])
        return products.first { $0.id == productID }
    }
}

extension RemoveAdsStoreKitClient {
    nonisolated static func transactionUpdateResults(
        productID: String = RemoveAdsStoreKitProduct.productID
    ) -> AsyncStream<RemoveAdsStoreKitResult> {
        AsyncStream { continuation in
            let task = Task {
                for await verificationResult in Transaction.updates {
                    switch verificationResult {
                    case .verified(let transaction):
                        guard transaction.productID == productID else { continue }
                        if transaction.revocationDate != nil {
                            continuation.yield(
                                RemoveAdsStoreKitResult(status: .revoked, productID: productID)
                            )
                        } else {
                            await transaction.finish()
                            continuation.yield(
                                RemoveAdsStoreKitResult(status: .purchased, productID: productID)
                            )
                        }
                    case .unverified(let transaction, _):
                        guard transaction.productID == productID else { continue }
                        continuation.yield(
                            RemoveAdsStoreKitResult(
                                status: .unverified,
                                productID: productID,
                                message: "Transaction update verification failed."
                            )
                        )
                    }
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
