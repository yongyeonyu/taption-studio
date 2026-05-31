package com.soseolgayumossi.taption.billing

enum class PremiumEntitlementStatus(val isPremiumActive: Boolean) {
    INACTIVE(false),
    PENDING(false),
    ACTIVE(true),
    REVOKED(false),
}

enum class PremiumEntitlementSource {
    DEFAULT_FREE,
    GOOGLE_PLAY_BILLING,
    RESTORED_PURCHASE,
    DEBUG_OVERRIDE,
    CACHED_STATE,
}

data class PremiumEntitlementState(
    val status: PremiumEntitlementStatus = PremiumEntitlementStatus.INACTIVE,
    val source: PremiumEntitlementSource = PremiumEntitlementSource.DEFAULT_FREE,
) {
    val isPremiumActive: Boolean
        get() = status.isPremiumActive

    companion object {
        val free = PremiumEntitlementState()
        val premium = PremiumEntitlementState(
            status = PremiumEntitlementStatus.ACTIVE,
            source = PremiumEntitlementSource.GOOGLE_PLAY_BILLING,
        )
    }
}

enum class PremiumDebugOverride(val persistedValue: String?) {
    LIVE(null),
    FREE("free"),
    PREMIUM("premium");

    companion object {
        fun parse(rawValue: String?): PremiumDebugOverride? {
            val normalized = rawValue
                ?.trim()
                ?.lowercase()
                ?.takeIf { it.isNotEmpty() }
                ?: return null

            return when (normalized) {
                "live", "default", "billing" -> LIVE
                "free", "off", "0", "false" -> FREE
                "premium", "paid", "pro", "on", "1", "true" -> PREMIUM
                else -> null
            }
        }

        fun fromProcess(debugBuild: Boolean): PremiumDebugOverride {
            if (!debugBuild) return LIVE

            val environmentOverride = parse(System.getenv("AISS_DEBUG_PREMIUM_OVERRIDE"))
            if (environmentOverride != null) return environmentOverride

            return parse(System.getProperty("AISS_DEBUG_PREMIUM_OVERRIDE")) ?: LIVE
        }
    }
}

object PremiumProductCatalog {
    const val PRODUCT_ID = "com.soseolgayumossi.easycaption.removeads"
    const val DISPLAY_NAME = "Premium"
    const val DESCRIPTION = "Unlock Premium tools and export burned-in subtitle video."
}

data class PremiumProductPresentation(
    val productId: String,
    val displayName: String,
    val description: String,
    val displayPrice: String,
) {
    companion object {
        val unavailable = PremiumProductPresentation(
            productId = PremiumProductCatalog.PRODUCT_ID,
            displayName = PremiumProductCatalog.DISPLAY_NAME,
            description = PremiumProductCatalog.DESCRIPTION,
            displayPrice = "",
        )
    }
}

enum class PremiumBillingConnectionState {
    IDLE,
    CONNECTING,
    READY,
    DISCONNECTED,
    UNAVAILABLE,
}

data class PremiumBillingSnapshot(
    val entitlement: PremiumEntitlementState = PremiumEntitlementState.free,
    val product: PremiumProductPresentation = PremiumProductPresentation.unavailable,
    val connectionState: PremiumBillingConnectionState = PremiumBillingConnectionState.IDLE,
    val debugOverride: PremiumDebugOverride = PremiumDebugOverride.LIVE,
    val isPurchasing: Boolean = false,
    val isRestoring: Boolean = false,
    val statusMessage: String? = null,
    val errorMessage: String? = null,
) {
    val isPremiumActive: Boolean
        get() = entitlement.isPremiumActive

    val usesLiveBilling: Boolean
        get() = debugOverride == PremiumDebugOverride.LIVE
}
