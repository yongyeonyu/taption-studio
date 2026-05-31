package com.soseolgayumossi.taption.billing

import org.junit.Assert.assertEquals
import org.junit.Test

class AndroidPremiumEntitlementResolverTest {
    @Test
    fun liveOverrideKeepsLiveEntitlement() {
        val liveState = PremiumEntitlementState(
            status = PremiumEntitlementStatus.PENDING,
            source = PremiumEntitlementSource.GOOGLE_PLAY_BILLING,
        )

        assertEquals(
            liveState,
            AndroidPremiumEntitlementResolver.effectiveState(
                liveState = liveState,
                debugOverride = PremiumDebugOverride.LIVE,
            )
        )
    }

    @Test
    fun freeOverrideForcesInactiveEntitlement() {
        val effective = AndroidPremiumEntitlementResolver.effectiveState(
            liveState = PremiumEntitlementState.premium,
            debugOverride = PremiumDebugOverride.FREE,
        )

        assertEquals(PremiumEntitlementStatus.INACTIVE, effective.status)
        assertEquals(PremiumEntitlementSource.DEBUG_OVERRIDE, effective.source)
    }

    @Test
    fun premiumOverrideForcesActiveEntitlement() {
        val effective = AndroidPremiumEntitlementResolver.effectiveState(
            liveState = PremiumEntitlementState.free,
            debugOverride = PremiumDebugOverride.PREMIUM,
        )

        assertEquals(PremiumEntitlementStatus.ACTIVE, effective.status)
        assertEquals(PremiumEntitlementSource.DEBUG_OVERRIDE, effective.source)
    }

    @Test
    fun debugOverrideParserAcceptsCommonAliases() {
        assertEquals(PremiumDebugOverride.FREE, PremiumDebugOverride.parse("false"))
        assertEquals(PremiumDebugOverride.PREMIUM, PremiumDebugOverride.parse("paid"))
        assertEquals(PremiumDebugOverride.LIVE, PremiumDebugOverride.parse("live"))
    }
}
