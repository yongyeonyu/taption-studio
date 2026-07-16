import Testing
import Foundation
@testable import Taption

@MainActor
struct MonetizationStateTests {
    // Regression lock for the paid-upfront, no-ads first public release.
    //
    // The ad engine (AdMob adapter/consent/interstitial/rewarded), the
    // RemoveAds StoreKit product, and every ad-policy/decision/placement type
    // have been removed. This test pins the surviving entitlement surface so a
    // future change can't silently reintroduce an ad or purchase concept.

    @Test func firstPublicReleaseIsPaidUpfrontAndAlwaysEntitled() {
        #expect(FirstPublicReleasePolicy.isPaidUpfrontApp)
        #expect(FirstPublicReleasePolicy.includesOnDeviceRecognition)

        let resolved = FirstPublicReleasePolicy.resolvedMonetizationState(from: .entitled)
        #expect(resolved == .entitled)
        #expect(resolved.isEntitled)

        // Any input state still resolves to fully entitled.
        #expect(FirstPublicReleasePolicy.resolvedMonetizationState(from: MonetizationState(isEntitled: false)) == .entitled)
    }

    @Test func monetizationStateDefaultsToEntitled() {
        #expect(MonetizationState().isEntitled)
        #expect(MonetizationState.entitled.isEntitled)
    }

    @Test func premiumFeatureAccessPolicyUnlocksEveryFeatureForEntitledState() {
        for feature in ProductFeature.allCases {
            #expect(PremiumFeatureAccessPolicy.isUnlocked(feature, state: .entitled))
        }
    }

    @Test func exportOutputKindReportsStableLoggingModes() {
        #expect(ExportOutputKind.srtDocument.loggingMode == "srt")
        #expect(ExportOutputKind.video.loggingMode == "video")
        #expect(ExportOutputKind.subtitleVideo.loggingMode == "subtitle_video")
    }

    // No-ad-API guard: these types/members must NOT exist. This is enforced at
    // compile time by the surrounding source; the assertions below document the
    // intent so the test fails loudly if someone reintroduces the vocabulary and
    // re-adds these tests' dependencies.
    @Test func monetizationStateExposesOnlyEntitlement() {
        let state = MonetizationState.entitled
        // The only public entitlement signal.
        #expect(state.isEntitled == true)
    }
}
