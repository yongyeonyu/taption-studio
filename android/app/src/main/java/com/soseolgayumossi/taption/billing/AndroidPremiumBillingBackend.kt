package com.soseolgayumossi.taption.billing

import android.app.Activity
import android.content.Context
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams

class AndroidPremiumBillingBackend(
    context: Context,
    private val snapshotStore: AndroidPremiumBillingSnapshotStore = AndroidPremiumBillingSnapshotStore(
        context.applicationContext,
    ),
    private val onSnapshot: (PremiumBillingSnapshot) -> Unit,
) : PurchasesUpdatedListener {
    private val appContext = context.applicationContext

    private var billingClient: BillingClient? = null
    private var liveEntitlementState: PremiumEntitlementState = snapshotStore.loadEntitlement()
    private var debugOverride: PremiumDebugOverride = snapshotStore.loadDebugOverride()
    private var productDetails: ProductDetails? = null
    private var snapshot: PremiumBillingSnapshot = PremiumBillingSnapshot(
        entitlement = AndroidPremiumEntitlementResolver.effectiveState(
            liveState = liveEntitlementState,
            debugOverride = debugOverride,
        ),
        debugOverride = debugOverride,
        statusMessage = debugOverrideStatusMessage(debugOverride),
    )

    fun start() {
        if (billingClient != null) {
            publish(snapshot)
            return
        }

        val client = BillingClient.newBuilder(appContext)
            .setListener(this)
            .enablePendingPurchases(
                PendingPurchasesParams.newBuilder()
                    .enableOneTimeProducts()
                    .build()
            )
            .enableAutoServiceReconnection()
            .build()
        billingClient = client

        publish(
            snapshot.copy(
                connectionState = PremiumBillingConnectionState.CONNECTING,
                statusMessage = debugOverrideStatusMessage(debugOverride)
                    ?: "Connecting to Google Play Billing...",
                errorMessage = null,
            )
        )

        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(billingResult: BillingResult) {
                if (billingResult.responseCode == BillingResponseCode.OK) {
                    publish(
                        snapshot.copy(
                            connectionState = PremiumBillingConnectionState.READY,
                            statusMessage = debugOverrideStatusMessage(debugOverride)
                                ?: "Google Play Billing ready.",
                            errorMessage = null,
                        )
                    )
                    queryProductDetails()
                    refreshEntitlement(restored = false, userInitiated = false)
                } else {
                    publish(
                        snapshot.copy(
                            connectionState = PremiumBillingConnectionState.UNAVAILABLE,
                            statusMessage = debugOverrideStatusMessage(debugOverride)
                                ?: "Google Play Billing unavailable.",
                            errorMessage = billingErrorMessage(
                                prefix = "Billing setup failed.",
                                billingResult = billingResult,
                            ),
                        )
                    )
                }
            }

            override fun onBillingServiceDisconnected() {
                publish(
                    snapshot.copy(
                        connectionState = PremiumBillingConnectionState.DISCONNECTED,
                        statusMessage = debugOverrideStatusMessage(debugOverride)
                            ?: "Billing service disconnected. The next action will reconnect automatically.",
                    )
                )
            }
        })
    }

    fun purchase(activity: Activity) {
        if (debugOverride != PremiumDebugOverride.LIVE) {
            publish(
                snapshot.copy(
                    statusMessage = "Debug override is active. Switch to Live to test Google Play purchase.",
                    errorMessage = null,
                )
            )
            return
        }

        val client = billingClient
        if (client == null) {
            start()
            publish(
                snapshot.copy(
                    statusMessage = "Billing was starting. Try Unlock Premium again in a moment.",
                    errorMessage = null,
                )
            )
            return
        }

        if (snapshot.connectionState != PremiumBillingConnectionState.READY) {
            publish(
                snapshot.copy(
                    statusMessage = "Google Play Billing is still connecting.",
                    errorMessage = null,
                )
            )
            return
        }

        val details = productDetails
        if (details == null) {
            queryProductDetails()
            publish(
                snapshot.copy(
                    statusMessage = "Checking the Premium product in Google Play...",
                    errorMessage = "Premium product unavailable. Confirm the Play Console product is configured.",
                )
            )
            return
        }

        val productParamsBuilder = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(details)
        details.oneTimePurchaseOfferDetailsList
            ?.firstOrNull()
            ?.offerToken
            ?.takeIf { it.isNotBlank() }
            ?.let(productParamsBuilder::setOfferToken)

        val billingFlowResult = client.launchBillingFlow(
            activity,
            BillingFlowParams.newBuilder()
                .setProductDetailsParamsList(listOf(productParamsBuilder.build()))
                .build(),
        )

        if (billingFlowResult.responseCode == BillingResponseCode.OK) {
            publish(
                snapshot.copy(
                    isPurchasing = true,
                    errorMessage = null,
                    statusMessage = "Waiting for Google Play purchase confirmation...",
                )
            )
        } else {
            publish(
                snapshot.copy(
                    isPurchasing = false,
                    errorMessage = billingErrorMessage(
                        prefix = "Unable to launch the Premium purchase flow.",
                        billingResult = billingFlowResult,
                    ),
                )
            )
        }
    }

    fun restore() {
        refreshEntitlement(restored = true, userInitiated = true)
    }

    fun setDebugOverride(override: PremiumDebugOverride) {
        debugOverride = override
        snapshotStore.saveDebugOverride(override)
        publish(
            snapshot.copy(
                entitlement = AndroidPremiumEntitlementResolver.effectiveState(
                    liveState = liveEntitlementState,
                    debugOverride = debugOverride,
                ),
                debugOverride = debugOverride,
                statusMessage = debugOverrideStatusMessage(debugOverride)
                    ?: snapshot.statusMessage,
                errorMessage = null,
            )
        )
    }

    fun close() {
        billingClient?.endConnection()
        billingClient = null
    }

    override fun onPurchasesUpdated(
        billingResult: BillingResult,
        purchases: MutableList<Purchase>?,
    ) {
        when (billingResult.responseCode) {
            BillingResponseCode.OK -> {
                processPurchases(
                    purchases = purchases.orEmpty(),
                    restored = false,
                    originMessage = "Premium active.",
                )
            }
            BillingResponseCode.USER_CANCELED -> {
                publish(
                    snapshot.copy(
                        isPurchasing = false,
                        errorMessage = null,
                        statusMessage = "Premium purchase canceled.",
                    )
                )
            }
            BillingResponseCode.ITEM_ALREADY_OWNED -> {
                publish(
                    snapshot.copy(
                        isPurchasing = false,
                        errorMessage = null,
                        statusMessage = "Premium already owned. Refreshing entitlement...",
                    )
                )
                refreshEntitlement(restored = true, userInitiated = false)
            }
            else -> {
                publish(
                    snapshot.copy(
                        isPurchasing = false,
                        errorMessage = billingErrorMessage(
                            prefix = "Premium purchase failed.",
                            billingResult = billingResult,
                        ),
                    )
                )
            }
        }
    }

    private fun queryProductDetails() {
        val client = billingClient ?: return
        val queryProduct = QueryProductDetailsParams.Product.newBuilder()
            .setProductId(PremiumProductCatalog.PRODUCT_ID)
            .setProductType(BillingClient.ProductType.INAPP)
            .build()
        val queryParams = QueryProductDetailsParams.newBuilder()
            .setProductList(listOf(queryProduct))
            .build()

        client.queryProductDetailsAsync(queryParams) { billingResult, productDetailsResult ->
            val details = productDetailsResult.productDetailsList.firstOrNull {
                it.productId == PremiumProductCatalog.PRODUCT_ID
            }
            if (billingResult.responseCode == BillingResponseCode.OK && details != null) {
                productDetails = details
                publish(
                    snapshot.copy(
                        product = details.toPresentation(),
                        errorMessage = snapshot.errorMessage
                            ?.takeUnless { it.startsWith("Premium product unavailable") },
                    )
                )
                return@queryProductDetailsAsync
            }

            productDetails = null
            val unfetchedMessage = productDetailsResult.unfetchedProductList.firstOrNull()
                ?.let { unfetched ->
                    "Unfetched status ${unfetched.statusCode} for ${unfetched.productId}."
                }
            publish(
                snapshot.copy(
                    product = PremiumProductPresentation.unavailable,
                    errorMessage = billingErrorMessage(
                        prefix = "Premium product unavailable.",
                        billingResult = billingResult,
                        detail = unfetchedMessage,
                    ),
                )
            )
        }
    }

    private fun refreshEntitlement(
        restored: Boolean,
        userInitiated: Boolean,
    ) {
        val client = billingClient
        if (client == null) {
            start()
            publish(
                snapshot.copy(
                    isRestoring = false,
                    errorMessage = "Billing was not ready. Reopen the gate after the connection finishes.",
                )
            )
            return
        }

        if (userInitiated) {
            publish(
                snapshot.copy(
                    isRestoring = true,
                    errorMessage = null,
                    statusMessage = "Checking Premium entitlement...",
                )
            )
        }

        val purchaseParams = QueryPurchasesParams.newBuilder()
            .setProductType(BillingClient.ProductType.INAPP)
            .build()

        client.queryPurchasesAsync(purchaseParams) { billingResult, purchases ->
            if (billingResult.responseCode != BillingResponseCode.OK) {
                publish(
                    snapshot.copy(
                        isRestoring = false,
                        errorMessage = billingErrorMessage(
                            prefix = if (restored) {
                                "Unable to restore Premium purchases."
                            } else {
                                "Unable to refresh Premium entitlement."
                            },
                            billingResult = billingResult,
                        ),
                    )
                )
                return@queryPurchasesAsync
            }

            processPurchases(
                purchases = purchases,
                restored = restored,
                originMessage = if (restored) {
                    "Premium restore check complete."
                } else {
                    "Premium entitlement refreshed."
                },
            )
        }
    }

    private fun processPurchases(
        purchases: List<Purchase>,
        restored: Boolean,
        originMessage: String,
    ) {
        val matchingPurchases = purchases.filter { purchase ->
            purchase.products.contains(PremiumProductCatalog.PRODUCT_ID)
        }

        val purchased = matchingPurchases.firstOrNull {
            it.purchaseState == Purchase.PurchaseState.PURCHASED
        }
        if (purchased != null) {
            acknowledgeIfNeeded(purchased)
            liveEntitlementState = PremiumEntitlementState(
                status = PremiumEntitlementStatus.ACTIVE,
                source = if (restored) {
                    PremiumEntitlementSource.RESTORED_PURCHASE
                } else {
                    PremiumEntitlementSource.GOOGLE_PLAY_BILLING
                },
            )
            snapshotStore.saveEntitlement(liveEntitlementState)
            publish(
                snapshot.copy(
                    entitlement = AndroidPremiumEntitlementResolver.effectiveState(
                        liveState = liveEntitlementState,
                        debugOverride = debugOverride,
                    ),
                    isPurchasing = false,
                    isRestoring = false,
                    statusMessage = if (debugOverride == PremiumDebugOverride.LIVE) {
                        originMessage
                    } else {
                        "Live Premium refreshed. ${debugOverrideStatusMessage(debugOverride)}"
                    },
                    errorMessage = null,
                )
            )
            return
        }

        val pending = matchingPurchases.firstOrNull {
            it.purchaseState == Purchase.PurchaseState.PENDING
        }
        if (pending != null) {
            liveEntitlementState = PremiumEntitlementState(
                status = PremiumEntitlementStatus.PENDING,
                source = PremiumEntitlementSource.GOOGLE_PLAY_BILLING,
            )
            snapshotStore.saveEntitlement(liveEntitlementState)
            publish(
                snapshot.copy(
                    entitlement = AndroidPremiumEntitlementResolver.effectiveState(
                        liveState = liveEntitlementState,
                        debugOverride = debugOverride,
                    ),
                    isPurchasing = false,
                    isRestoring = false,
                    statusMessage = "Premium purchase pending.",
                    errorMessage = null,
                )
            )
            return
        }

        liveEntitlementState = PremiumEntitlementState.free
        snapshotStore.saveEntitlement(liveEntitlementState)
        publish(
            snapshot.copy(
                entitlement = AndroidPremiumEntitlementResolver.effectiveState(
                    liveState = liveEntitlementState,
                    debugOverride = debugOverride,
                ),
                isPurchasing = false,
                isRestoring = false,
                statusMessage = if (restored) {
                    if (debugOverride == PremiumDebugOverride.LIVE) {
                        "No Premium purchase was found for this Play account."
                    } else {
                        "No live Premium purchase found. ${debugOverrideStatusMessage(debugOverride)}"
                    }
                } else {
                    debugOverrideStatusMessage(debugOverride)
                },
                errorMessage = null,
            )
        )
    }

    private fun acknowledgeIfNeeded(purchase: Purchase) {
        if (purchase.isAcknowledged) return

        billingClient?.acknowledgePurchase(
            AcknowledgePurchaseParams.newBuilder()
                .setPurchaseToken(purchase.purchaseToken)
                .build()
        ) { billingResult ->
            if (billingResult.responseCode != BillingResponseCode.OK) {
                publish(
                    snapshot.copy(
                        errorMessage = billingErrorMessage(
                            prefix = "Premium is active, but purchase acknowledgement failed.",
                            billingResult = billingResult,
                        ),
                    )
                )
            }
        }
    }

    private fun ProductDetails.toPresentation(): PremiumProductPresentation {
        val firstOffer = oneTimePurchaseOfferDetailsList?.firstOrNull()
        return PremiumProductPresentation(
            productId = productId,
            displayName = name,
            description = description.ifBlank { PremiumProductCatalog.DESCRIPTION },
            displayPrice = firstOffer?.formattedPrice ?: "",
        )
    }

    private fun publish(nextSnapshot: PremiumBillingSnapshot) {
        snapshot = nextSnapshot
        onSnapshot(nextSnapshot)
    }

    private fun debugOverrideStatusMessage(override: PremiumDebugOverride): String? {
        return when (override) {
            PremiumDebugOverride.LIVE -> null
            PremiumDebugOverride.FREE -> "Debug Free override active."
            PremiumDebugOverride.PREMIUM -> "Debug Premium override active."
        }
    }

    private fun billingErrorMessage(
        prefix: String,
        billingResult: BillingResult,
        detail: String? = null,
    ): String {
        val debugMessage = billingResult.debugMessage.takeIf { it.isNotBlank() }
        return listOfNotNull(
            prefix,
            "code=${billingResult.responseCode}",
            debugMessage,
            detail,
        ).joinToString(" ")
    }
}
