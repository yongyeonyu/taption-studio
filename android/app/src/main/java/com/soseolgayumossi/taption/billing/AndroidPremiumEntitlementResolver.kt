package com.soseolgayumossi.taption.billing

object AndroidPremiumEntitlementResolver {
    fun effectiveState(
        liveState: PremiumEntitlementState,
        debugOverride: PremiumDebugOverride,
    ): PremiumEntitlementState {
        return when (debugOverride) {
            PremiumDebugOverride.LIVE -> liveState
            PremiumDebugOverride.FREE -> PremiumEntitlementState(
                status = PremiumEntitlementStatus.INACTIVE,
                source = PremiumEntitlementSource.DEBUG_OVERRIDE,
            )
            PremiumDebugOverride.PREMIUM -> PremiumEntitlementState(
                status = PremiumEntitlementStatus.ACTIVE,
                source = PremiumEntitlementSource.DEBUG_OVERRIDE,
            )
        }
    }
}
