package com.soseolgayumossi.taption.billing

import android.content.Context
import com.soseolgayumossi.taption.BuildConfig

class AndroidPremiumBillingSnapshotStore(
    context: Context,
) {
    private val preferences = context.getSharedPreferences(
        "taption.android.premium",
        Context.MODE_PRIVATE,
    )

    fun loadEntitlement(): PremiumEntitlementState {
        val status = preferences.getString(KEY_ENTITLEMENT_STATUS, null)
            ?.let(PremiumEntitlementStatus::valueOf)
            ?: return PremiumEntitlementState.free
        val source = preferences.getString(KEY_ENTITLEMENT_SOURCE, null)
            ?.let(PremiumEntitlementSource::valueOf)
            ?: PremiumEntitlementSource.CACHED_STATE
        return PremiumEntitlementState(status = status, source = source)
    }

    fun saveEntitlement(state: PremiumEntitlementState) {
        preferences.edit()
            .putString(KEY_ENTITLEMENT_STATUS, state.status.name)
            .putString(KEY_ENTITLEMENT_SOURCE, state.source.name)
            .apply()
    }

    fun loadDebugOverride(): PremiumDebugOverride {
        val processOverride = PremiumDebugOverride.fromProcess(BuildConfig.DEBUG)
        if (processOverride != PremiumDebugOverride.LIVE) {
            return processOverride
        }

        if (!BuildConfig.DEBUG) return PremiumDebugOverride.LIVE

        return PremiumDebugOverride.parse(
            preferences.getString(KEY_DEBUG_OVERRIDE, null)
        ) ?: PremiumDebugOverride.LIVE
    }

    fun saveDebugOverride(override: PremiumDebugOverride) {
        if (!BuildConfig.DEBUG) return

        preferences.edit()
            .putString(KEY_DEBUG_OVERRIDE, override.persistedValue)
            .apply()
    }

    companion object {
        private const val KEY_ENTITLEMENT_STATUS = "entitlement_status"
        private const val KEY_ENTITLEMENT_SOURCE = "entitlement_source"
        private const val KEY_DEBUG_OVERRIDE = "debug_override"
    }
}
