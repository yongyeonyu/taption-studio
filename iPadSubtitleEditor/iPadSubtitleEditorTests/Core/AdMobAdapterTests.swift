import Testing
@testable import iPadSubtitleEditor

struct AdMobAdapterTests {
    @Test func placeholderCatalogCreatesConfiguredHomeBannerForFreePlacements() {
        let configuration = AdMobRuntimeConfiguration.current()
        let homeDecision = MonetizationPolicy.decision(for: .homeBanner, state: .free)
        let exportDecision = MonetizationPolicy.decision(for: .subtitleVideoExport, state: .free)

        let homeRequest = AdMobAdUnitCatalog.request(for: homeDecision, context: "home")
        let exportRequest = AdMobAdUnitCatalog.request(for: exportDecision, context: "export")

        #expect(homeRequest.shouldShowAd == true)
        #expect(homeRequest.adUnit?.provider == .admob)
        #expect(homeRequest.adUnit?.isTestUnit == configuration.usesSampleHomeBannerAdUnitID)
        #expect(homeRequest.adUnit?.adUnitID == configuration.homeBannerAdUnitID)
        #expect(exportRequest.format == .rewardedThirtySeconds)
        #expect(exportRequest.requiredWatchSeconds == 30)
        #expect(exportRequest.adUnit?.adUnitID == "test.subtitle_video_export.rewarded_30s")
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
        let decision = MonetizationPolicy.decision(for: .videoExport, state: .free)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "video_export")

        let prepare = await adapter.prepareAd(request)
        let show = await adapter.showAd(request)

        #expect(prepare.status == .ready)
        #expect(prepare.provider == .placeholder)
        #expect(prepare.placement == .videoExport)
        #expect(prepare.requiredWatchSeconds == 30)
        #expect(prepare.adAllowedToContinue == false)
        #expect(show.status == .completed)
        #expect(show.adAllowedToContinue == true)
    }

    @Test func placeholderAdapterKeepsPersistentRemoveAdsBanners() async {
        let adapter = PlaceholderAdMobAdapter()
        let decision = MonetizationPolicy.decision(for: .helpBanner, state: .removeAdsActive)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "help")

        let prepare = await adapter.prepareAd(request)
        let show = await adapter.showAd(request)

        #expect(request.shouldShowAd == true)
        #expect(request.adUnit?.adUnitID == "test.help_banner.banner")
        #expect(prepare.status == .ready)
        #expect(prepare.format == .banner)
        #expect(prepare.adUnitID == "test.help_banner.banner")
        #expect(prepare.adAllowedToContinue == false)
        #expect(show.status == .completed)
        #expect(show.adAllowedToContinue == true)
    }
}
