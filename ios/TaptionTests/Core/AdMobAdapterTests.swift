import Foundation
import Testing
@testable import Taption

@MainActor
struct AdMobAdapterTests {
    @Test func adUnitCatalogCreatesConfiguredLiveUnitsForFreePlacements() {
        let configuration = AdMobRuntimeConfiguration.current()
        let launchDecision = MonetizationPolicy.decision(for: .appLaunchInterstitial, state: .free)
        let homeDecision = MonetizationPolicy.decision(for: .homeBanner, state: .free)
        let srtDecision = MonetizationPolicy.decision(for: .srtExport, state: .free)
        let exportDecision = MonetizationPolicy.decision(for: .subtitleVideoExport, state: .free)

        let launchRequest = AdMobAdUnitCatalog.request(for: launchDecision, context: "launch")
        let homeRequest = AdMobAdUnitCatalog.request(for: homeDecision, context: "home")
        let srtRequest = AdMobAdUnitCatalog.request(for: srtDecision, context: "srt_export")
        let exportRequest = AdMobAdUnitCatalog.request(for: exportDecision, context: "export")

        #expect(launchRequest.shouldShowAd == true)
        #expect(launchRequest.placement == .appLaunchInterstitial)
        #expect(launchRequest.adUnit?.provider == .admob)
        #expect(launchRequest.adUnit?.isTestUnit == configuration.usesSampleSaveInterstitialAdUnitID)
        #expect(launchRequest.adUnit?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(homeRequest.shouldShowAd == true)
        #expect(homeRequest.adUnit?.provider == .admob)
        #expect(homeRequest.adUnit?.isTestUnit == configuration.usesSampleHomeBannerAdUnitID)
        #expect(homeRequest.adUnit?.adUnitID == configuration.homeBannerAdUnitID)
        #expect(srtRequest.shouldShowAd == true)
        #expect(srtRequest.adUnit?.provider == .admob)
        #expect(srtRequest.adUnit?.isTestUnit == configuration.usesSampleSaveInterstitialAdUnitID)
        #expect(srtRequest.adUnit?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(exportRequest.shouldShowAd == true)
        #expect(exportRequest.format == .rewardedThirtySeconds)
        #expect(exportRequest.requiredWatchSeconds == 30)
        #expect(exportRequest.adUnit?.provider == .admob)
        #expect(exportRequest.adUnit?.isTestUnit == configuration.usesSampleRewardedExportAdUnitID)
        #expect(exportRequest.adUnit?.adUnitID == configuration.rewardedExportAdUnitID)
    }

    @Test func removeAdsDecisionBuildsSkippedRequestWithoutAdUnit() {
        let decision = MonetizationPolicy.decision(for: .srtExport, state: .removeAdsActive)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "srt_export")

        #expect(request.shouldShowAd == false)
        #expect(request.purchaseState == "remove_ads")
        #expect(request.format == .none)
        #expect(request.adUnit == nil)
    }

    @Test func placeholderAdapterPreparesAndCompletesFreeAds() async {
        let adapter = PlaceholderAdMobAdapter()
        let configuration = AdMobRuntimeConfiguration.current()
        let decision = MonetizationPolicy.decision(for: .videoExport, state: .free)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "video_export")

        let prepare = await adapter.prepareAd(request)
        let show = await adapter.showAd(request)

        #expect(prepare.status == .ready)
        #expect(prepare.provider == .admob)
        #expect(prepare.placement == .videoExport)
        #expect(prepare.adUnitID == configuration.rewardedExportAdUnitID)
        #expect(prepare.requiredWatchSeconds == 30)
        #expect(prepare.adAllowedToContinue == false)
        #expect(show.status == .completed)
        #expect(show.provider == .admob)
        #expect(show.adUnitID == configuration.rewardedExportAdUnitID)
        #expect(show.adAllowedToContinue == true)
    }

    @Test func placeholderAdapterSkipsRemoveAdsBanners() async {
        let adapter = PlaceholderAdMobAdapter()
        let decision = MonetizationPolicy.decision(for: .helpBanner, state: .removeAdsActive)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "help")

        let prepare = await adapter.prepareAd(request)
        let show = await adapter.showAd(request)

        #expect(request.shouldShowAd == false)
        #expect(request.adUnit?.adUnitID == nil)
        #expect(prepare.status == .skipped)
        #expect(prepare.format == .none)
        #expect(prepare.adUnitID == "")
        #expect(prepare.adAllowedToContinue == true)
        #expect(show.status == .skipped)
        #expect(show.adAllowedToContinue == true)
    }

    @Test func consentManagerNoOpsWhenPublicReleaseDisallowsConsentSurfaces() async {
        let manager = AdMobConsentManager.shared

        manager.refreshConsentStatusIfNeeded(allowsConsentSurfaces: false)
        let didStart = await manager.waitForMobileAdsStartup(
            timeoutSeconds: 0,
            allowsConsentSurfaces: false
        )
        manager.presentPrivacyOptionsForm(allowsConsentSurfaces: false)

        #expect(didStart == false)
        #expect(manager.canRequestAds == false)
        #expect(manager.isPrivacyOptionsRequired == false)
        #expect(manager.lastErrorDescription == nil)
    }

    @Test func homeBannerFallbackPolicyUsesInternalSampleOnlyForAdMobNoFill() {
        let noFillError = NSError(domain: "com.google.admob", code: 1)

        #expect(
            HomeBannerAdFallbackPolicy.shouldUseInternalSampleAd(
                for: noFillError,
                allowsInternalSampleFallback: true,
                isUsingSampleAdUnit: false
            )
        )
        #expect(
            HomeBannerAdFallbackPolicy.shouldUseInternalSampleAd(
                for: noFillError,
                allowsInternalSampleFallback: false,
                isUsingSampleAdUnit: false
            ) == false
        )
        #expect(
            HomeBannerAdFallbackPolicy.shouldUseInternalSampleAd(
                for: noFillError,
                allowsInternalSampleFallback: true,
                isUsingSampleAdUnit: true
            ) == false
        )
    }

    @Test func homeBannerFallbackPolicyIgnoresNonNoFillErrors() {
        let networkError = NSError(domain: "com.google.admob", code: 2)
        let unrelatedError = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)

        #expect(
            HomeBannerAdFallbackPolicy.shouldUseInternalSampleAd(
                for: networkError,
                allowsInternalSampleFallback: true,
                isUsingSampleAdUnit: false
            ) == false
        )
        #expect(
            HomeBannerAdFallbackPolicy.shouldUseInternalSampleAd(
                for: unrelatedError,
                allowsInternalSampleFallback: true,
                isUsingSampleAdUnit: false
            ) == false
        )
    }
}
