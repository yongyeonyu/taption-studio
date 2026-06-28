import Testing
import Foundation
@testable import Taption

@MainActor
struct MonetizationStateTests {
    @Test func firstPublicReleasePolicyUsesPaidUpfrontNoAdRuntimeState() {
        let runtimeState = FirstPublicReleasePolicy.resolvedMonetizationState(
            from: .free,
            environment: [:],
            isRunningTests: false
        )

        #expect(FirstPublicReleasePolicy.isPaidUpfrontApp)
        #expect(FirstPublicReleasePolicy.includesOnDeviceRecognition)
        #expect(!FirstPublicReleasePolicy.allowsAdSurfaces(environment: [:], isRunningTests: false))
        #expect(!FirstPublicReleasePolicy.allowsRemoveAdsProductSurface(environment: [:], isRunningTests: false))
        #expect(!FirstPublicReleasePolicy.allowsAdConsentSurfaces(environment: [:], isRunningTests: false))
        #expect(runtimeState == .paidUpfrontActive)
        #expect(runtimeState.purchaseStateForLogging == "remove_ads")
        #expect(runtimeState.source == .paidUpfrontApp)

        for placement in MonetizationAdPlacement.allCases {
            let decision = MonetizationPolicy.decision(for: placement, state: runtimeState)
            let request = AdMobAdUnitCatalog.request(for: decision, context: "public_release_audit")
            #expect(decision.shouldShowAd == false)
            #expect(decision.format == .none)
            #expect(decision.reason == "remove_ads_active")
            #expect(request.shouldShowAd == false)
            #expect(request.adUnit == nil)
        }
    }

    @Test func defaultStateIsFreeAndSRTSaveUsesShortAd() {
        let state = MonetizationState.free
        let decision = MonetizationPolicy.decision(for: .srtExport, state: state)

        #expect(state.plan == .free)
        #expect(state.purchaseStateForLogging == "free")
        #expect(state.removesAds == false)
        #expect(decision.shouldShowAd == true)
        #expect(decision.format == .shortInterstitial)
        #expect(decision.requiredWatchSeconds == nil)
        #expect(decision.placement.isExportGate == true)
    }

    @Test func freeExportPoliciesUseThirtySecondGateForVideoOutputs() {
        let videoDecision = MonetizationPolicy.decision(for: .videoExport, state: .free)
        #expect(videoDecision.shouldShowAd == true)
        #expect(videoDecision.format == .rewardedThirtySeconds)
        #expect(videoDecision.requiredWatchSeconds == 30)
        #expect(videoDecision.placement.isExportGate == true)

        let subtitleVideoDecision = MonetizationPolicy.decision(for: .subtitleVideoExport, state: .free)
        #expect(subtitleVideoDecision.shouldShowAd == true)
        #expect(subtitleVideoDecision.format == .rewardedThirtySeconds)
        #expect(subtitleVideoDecision.requiredWatchSeconds == 30)
        #expect(subtitleVideoDecision.placement.isExportGate == true)

        let launchDecision = MonetizationPolicy.decision(for: .appLaunchInterstitial, state: .free)
        #expect(launchDecision.shouldShowAd == true)
        #expect(launchDecision.format == .shortInterstitial)
        #expect(launchDecision.requiredWatchSeconds == nil)
        #expect(launchDecision.placement == .appLaunchInterstitial)
        #expect(launchDecision.purchaseState == "free")
        #expect(launchDecision.reason == "free_plan")
    }

    @Test func exportOutputPolicyMatchesFreeAndRemoveAdsProductRules() {
        let freeExpectations: [(ExportOutputKind, MonetizationAdPlacement, MonetizationAdFormat, Int?)] = [
            (.srtDocument, .srtExport, .shortInterstitial, nil),
            (.video, .videoExport, .rewardedThirtySeconds, 30),
            (.subtitleVideo, .subtitleVideoExport, .rewardedThirtySeconds, 30)
        ]

        for (output, placement, format, requiredWatchSeconds) in freeExpectations {
            let freeDecision = ExportMonetizationPolicy.decision(for: output, state: .free)
            let removeAdsDecision = ExportMonetizationPolicy.decision(for: output, state: .removeAdsActive)

            #expect(output.adPlacement == placement)
            #expect(freeDecision.placement == placement)
            #expect(freeDecision.purchaseState == "free")
            #expect(freeDecision.shouldShowAd == (format != .none))
            #expect(freeDecision.format == format)
            #expect(freeDecision.requiredWatchSeconds == requiredWatchSeconds)
            #expect(freeDecision.reason == "free_plan")

            #expect(removeAdsDecision.placement == placement)
            #expect(removeAdsDecision.purchaseState == "remove_ads")
            #expect(removeAdsDecision.shouldShowAd == false)
            #expect(removeAdsDecision.format == .none)
            #expect(removeAdsDecision.requiredWatchSeconds == nil)
        }
    }

    @Test func exportOutputPolicyBuildsStableAdRequestsForFutureExportStateModel() {
        let configuration = AdMobRuntimeConfiguration.current()
        let srtRequest = ExportMonetizationPolicy.request(for: .srtDocument, state: .free)
        let videoRequest = ExportMonetizationPolicy.request(for: .video, state: .free)
        let subtitleVideoRequest = ExportMonetizationPolicy.request(for: .subtitleVideo, state: .free)
        let removeAdsRequest = ExportMonetizationPolicy.request(for: .subtitleVideo, state: .removeAdsActive)

        #expect(srtRequest.context == "srt")
        #expect(srtRequest.adUnit?.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(srtRequest.requiredWatchSeconds == nil)

        #expect(videoRequest.context == "video")
        #expect(videoRequest.adUnit?.adUnitID == configuration.rewardedExportAdUnitID)
        #expect(videoRequest.adUnit?.provider == .admob)
        #expect(videoRequest.requiredWatchSeconds == 30)

        #expect(subtitleVideoRequest.context == "subtitle_video")
        #expect(subtitleVideoRequest.adUnit?.adUnitID == configuration.rewardedExportAdUnitID)
        #expect(subtitleVideoRequest.adUnit?.provider == .admob)
        #expect(subtitleVideoRequest.requiredWatchSeconds == 30)
        #expect(subtitleVideoRequest.format == .rewardedThirtySeconds)

        #expect(removeAdsRequest.context == "subtitle_video")
        #expect(removeAdsRequest.shouldShowAd == false)
        #expect(removeAdsRequest.adUnit == nil)
        #expect(removeAdsRequest.format == .none)
    }

    @Test func speechAutoCaptionPolicyRequiresPremiumAndUnlocksWithPaidState() {
        let freeDecision = SpeechAutoCaptionMonetizationPolicy.decision(for: .free)
        let removeAdsDecision = SpeechAutoCaptionMonetizationPolicy.decision(for: .removeAdsActive)

        #expect(freeDecision.purchaseState == "free")
        #expect(freeDecision.isAvailableInCurrentBuild == false)
        #expect(freeDecision.includedInRemoveAds == true)
        #expect(freeDecision.futureTier == nil)
        #expect(freeDecision.reason == "premium_required")

        #expect(removeAdsDecision.purchaseState == "remove_ads")
        #expect(removeAdsDecision.isAvailableInCurrentBuild == true)
        #expect(removeAdsDecision.includedInRemoveAds == true)
        #expect(removeAdsDecision.futureTier == nil)
        #expect(removeAdsDecision.reason == "premium_active")
    }

    @Test func debugPremiumOverrideParsesKnownValues() {
        #expect(
            MonetizationState.debugPremiumOverride(from: ["AISS_DEBUG_PREMIUM_OVERRIDE": "premium"])
                == MonetizationState(
                    removeAdsStatus: .active,
                    source: .testOverride
                )
        )
        #expect(
            MonetizationState.debugPremiumOverride(from: ["AISS_DEBUG_PREMIUM_OVERRIDE": "free"])
                == MonetizationState(
                    removeAdsStatus: .inactive,
                    source: .testOverride
                )
        )
        #expect(
            MonetizationState.debugPremiumOverride(from: ["AISS_DEBUG_PREMIUM_OVERRIDE": "unknown"])
                == nil
        )
    }

    @Test func removeAdsActiveSuppressesBannersAndExportGates() {
        for placement in MonetizationAdPlacement.allCases {
            let decision = MonetizationPolicy.decision(for: placement, state: .removeAdsActive)

            #expect(decision.purchaseState == "remove_ads")
            #expect(decision.shouldShowAd == false)
            #expect(decision.format == .none)
            #expect(decision.requiredWatchSeconds == nil)
            #expect(decision.reason == "remove_ads_active")
        }
    }

    @Test func pendingOrRevokedRemoveAdsDoesNotSuppressFreeAds() {
        for status in [MonetizationEntitlementStatus.pending, .revoked, .inactive] {
            let state = MonetizationState(
                removeAdsStatus: status,
                source: .storeKit
            )
            let decision = MonetizationPolicy.decision(for: .homeBanner, state: state)

            #expect(state.plan == .free)
            #expect(decision.purchaseState == "free")
            #expect(decision.shouldShowAd == true)
            #expect(decision.format == .banner)
            #expect(decision.placement.isExportGate == false)
        }
    }

    @Test func homeBannerPresentationShowsTopBannerForFreeAndHidesItForRemoveAds() {
        let configuration = AdMobRuntimeConfiguration.current()
        let freePresentation = HomeBannerAdPresentation.presentation(for: .free)
        let removeAdsPresentation = HomeBannerAdPresentation.presentation(for: .removeAdsActive)

        #expect(freePresentation.isVisible == true)
        #expect(freePresentation.placement == .homeBanner)
        #expect(freePresentation.purchaseState == "free")
        #expect(freePresentation.format == .banner)
        #expect(freePresentation.provider == .admob)
        #expect(freePresentation.isTestUnit == configuration.usesSampleHomeBannerAdUnitID)
        #expect(freePresentation.adUnitID == configuration.homeBannerAdUnitID)
        #expect(freePresentation.accessibilityValue.contains(configuration.homeBannerAdUnitID))

        #expect(removeAdsPresentation.isVisible == false)
        #expect(removeAdsPresentation.placement == .homeBanner)
        #expect(removeAdsPresentation.purchaseState == "remove_ads")
        #expect(removeAdsPresentation.format == .none)
        #expect(removeAdsPresentation.provider == .placeholder)
        #expect(removeAdsPresentation.isTestUnit == false)
        #expect(removeAdsPresentation.adUnitID == "")
        #expect(removeAdsPresentation.accessibilityValue == "home_banner | hidden | remove_ads")
    }

    @Test func exportAdGatePresentationShowsSaveSummaryForFreeAndRemoveAds() throws {
        let configuration = AdMobRuntimeConfiguration.current()
        let freeDecision = MonetizationPolicy.decision(for: .srtExport, state: .free)
        let freeRequest = AdMobAdUnitCatalog.request(for: freeDecision, context: "srt_export")
        let freePresentation = ExportAdGatePresentation.presentation(
            for: freeRequest,
            changedSubtitleCount: 3,
            textChangeCount: 2,
            timingChangeCount: 1,
            currentFilename: "current.srt",
            saveAsFilename: "current_00.srt"
        )

        #expect(freePresentation.placement == .srtExport)
        #expect(freePresentation.purchaseState == "free")
        #expect(freePresentation.format == .shortInterstitial)
        #expect(freePresentation.requiredWatchSeconds == nil)
        #expect(freePresentation.adUnitID == configuration.saveInterstitialAdUnitID)
        #expect(freePresentation.accessibilityValue.contains("srt_export"))
        #expect(freePresentation.changedSubtitleCount == 3)
        #expect(freePresentation.currentFilename == "current.srt")

        let removeAdsDecision = MonetizationPolicy.decision(for: .srtExport, state: .removeAdsActive)
        let removeAdsRequest = AdMobAdUnitCatalog.request(for: removeAdsDecision, context: "srt_export")
        let removeAdsPresentation = ExportAdGatePresentation.presentation(
            for: removeAdsRequest,
            changedSubtitleCount: 0,
            textChangeCount: 0,
            timingChangeCount: 0,
            currentFilename: "current.srt",
            saveAsFilename: "current_00.srt"
        )
        #expect(removeAdsPresentation.placement == .srtExport)
        #expect(removeAdsPresentation.format == .none)
        #expect(removeAdsPresentation.adUnitID.isEmpty)
    }

    @Test func storeKitResultsMapToMonetizationStates() {
        let purchased = RemoveAdsStoreKitResult(status: .purchased)
        let restored = RemoveAdsStoreKitResult(status: .restored)
        let pending = RemoveAdsStoreKitResult(status: .pending)
        let cancelled = RemoveAdsStoreKitResult(status: .userCancelled)
        let revoked = RemoveAdsStoreKitResult(status: .revoked)

        #expect(purchased.monetizationState == .removeAdsActive)
        #expect(restored.monetizationState.removeAdsStatus == .active)
        #expect(restored.monetizationState.source == .restoredPurchase)
        #expect(pending.monetizationState.removeAdsStatus == .pending)
        #expect(pending.monetizationState.removesAds == false)
        #expect(cancelled.monetizationState == .free)
        #expect(revoked.monetizationState.removeAdsStatus == .revoked)
        #expect(revoked.monetizationState.removesAds == false)
    }

    @Test func storeKitConfigurationDefinesRemoveAdsNonConsumable() throws {
        let configURL = try storeKitConfigurationURL()
        let data = try Data(contentsOf: configURL)
        let configuration = try JSONDecoder().decode(StoreKitConfiguration.self, from: data)

        #expect(configuration.products.count == 1)
        let product = try #require(configuration.products.first)
        #expect(product.productID == RemoveAdsStoreKitProduct.productID)
        #expect(product.referenceName == RemoveAdsStoreKitProduct.referenceName)
        #expect(product.type == "NonConsumable")
        #expect(product.displayPrice == "2.99")
        #expect(product.familyShareable == true)
        #expect(product.localizations.contains { localization in
            localization.locale == "en_US"
                && localization.displayName == RemoveAdsStoreKitProduct.displayName
                && localization.description.contains("Premium")
        })
    }

    private func storeKitConfigurationURL() throws -> URL {
        let testFile = URL(fileURLWithPath: #filePath)
        let projectRoot = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let configURL = projectRoot.appendingPathComponent(RemoveAdsStoreKitProduct.storeKitConfigurationPath)
        #expect(FileManager.default.fileExists(atPath: configURL.path))
        return configURL
    }
}

private struct StoreKitConfiguration: Decodable {
    let products: [StoreKitProduct]
}

private struct StoreKitProduct: Decodable {
    let displayPrice: String
    let familyShareable: Bool
    let productID: String
    let referenceName: String
    let type: String
    let localizations: [StoreKitProductLocalization]
}

private struct StoreKitProductLocalization: Decodable {
    let description: String
    let displayName: String
    let locale: String
}
