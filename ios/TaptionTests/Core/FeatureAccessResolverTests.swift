import Foundation
import Testing
@testable import Taption

@MainActor
struct FeatureAccessResolverTests {
    @Test func whenFeatureIsNotVisibleThenAccessStateIsHidden() {
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "release"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        // Release channel has default ProductSurfaceMode = .release, meaning voiceTools is not visible.
        
        let freeState = MonetizationState(removeAdsStatus: .inactive, source: .testOverride)
        let resolved = FeatureAccessResolver.resolve(.voiceTools, productManager: productManager, monetizationState: freeState)
        
        #expect(resolved == .hidden)
    }

    @Test func whenFeatureIsVisibleAndAdsRemovedThenAccessStateIsEnabled() {
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        // Internal channel defaults to .beta, so voiceTools is visible.
        
        let paidState = MonetizationState(removeAdsStatus: .active, source: .testOverride)
        let resolved = FeatureAccessResolver.resolve(.voiceTools, productManager: productManager, monetizationState: paidState)
        
        #expect(resolved == .enabled)
    }

    @Test func whenFeatureIsVisibleAndAdsActiveThenAccessStateIsUpsell() {
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        
        let freeState = MonetizationState(removeAdsStatus: .inactive, source: .testOverride)
        let resolved = FeatureAccessResolver.resolve(.voiceTools, productManager: productManager, monetizationState: freeState)
        
        #expect(resolved == .upsell)
    }

    @Test func snapshotCorrectlyBindsAllFeatures() {
        let appEnv = AppEnvironment(environment: ["AISS_APP_CHANNEL": "internal"])
        let productManager = ProductManager(appEnvironment: appEnv, defaults: UserDefaults.standard)
        let freeState = MonetizationState(removeAdsStatus: .inactive, source: .testOverride)
        
        let snapshot = FeatureAccessResolver.snapshot(productManager: productManager, monetizationState: freeState)
        
        #expect(snapshot.voiceTools == .upsell)
        #expect(snapshot.lumaTools == .upsell)
        #expect(snapshot.iconAlignment == .enabled)
    }
}
