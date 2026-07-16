import Foundation

/// The first public release is a paid-upfront app with no in-app purchases, so
/// there is no product load, purchase, restore, or entitlement-sync flow.
///
/// Only the legacy storage key is retained, so `MonetizationManager` can clear
/// any local-unlock value written by earlier internal builds when resetting to
/// channel defaults.
enum PremiumEntitlementBackend {
    nonisolated static let localPremiumUnlockKey = "premium.local_unlock_active"
}
