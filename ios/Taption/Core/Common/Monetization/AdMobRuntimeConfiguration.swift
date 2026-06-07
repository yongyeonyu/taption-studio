import Foundation

struct AdMobRuntimeConfiguration: Equatable, Sendable {
    nonisolated static let infoDictionaryAppIDKey = "GADApplicationIdentifier"
    nonisolated static let infoDictionaryHomeBannerAdUnitIDKey = "TaptionHomeBannerAdUnitID"
    nonisolated static let infoDictionarySaveInterstitialAdUnitIDKey = "TaptionSaveInterstitialAdUnitID"
    nonisolated static let infoDictionaryRewardedExportAdUnitIDKey = "TaptionRewardedExportAdUnitID"
    nonisolated static let sampleApplicationID = "ca-app-pub-3940256099942544~1458002511"
    nonisolated static let sampleAdaptiveBannerAdUnitID = "ca-app-pub-3940256099942544/2435281174"
    nonisolated static let sampleInterstitialAdUnitID = "ca-app-pub-3940256099942544/4411468910"
    nonisolated static let sampleRewardedExportAdUnitID = "ca-app-pub-3940256099942544/5224354917"

    let applicationID: String
    let homeBannerAdUnitID: String
    let saveInterstitialAdUnitID: String
    let rewardedExportAdUnitID: String

    nonisolated var usesSampleApplicationID: Bool {
        applicationID == Self.sampleApplicationID
    }

    nonisolated var usesSampleHomeBannerAdUnitID: Bool {
        homeBannerAdUnitID == Self.sampleAdaptiveBannerAdUnitID
    }

    nonisolated var usesSampleSaveInterstitialAdUnitID: Bool {
        saveInterstitialAdUnitID == Self.sampleInterstitialAdUnitID
    }

    nonisolated var usesSampleRewardedExportAdUnitID: Bool {
        rewardedExportAdUnitID == Self.sampleRewardedExportAdUnitID
    }

    nonisolated static func current(bundle: Bundle = Bundle(for: BundleToken.self)) -> AdMobRuntimeConfiguration {
        let resolvedBundle: Bundle
        if bundle.object(forInfoDictionaryKey: infoDictionaryAppIDKey) != nil {
            resolvedBundle = bundle
        } else if Bundle.main.object(forInfoDictionaryKey: infoDictionaryAppIDKey) != nil {
            resolvedBundle = Bundle.main
        } else {
            resolvedBundle = bundle
        }

        let applicationID = normalizedString(
            resolvedBundle.object(forInfoDictionaryKey: infoDictionaryAppIDKey) as? String
        ) ?? sampleApplicationID
        let homeBannerAdUnitID = normalizedString(
            resolvedBundle.object(forInfoDictionaryKey: infoDictionaryHomeBannerAdUnitIDKey) as? String
        ) ?? sampleAdaptiveBannerAdUnitID
        let saveInterstitialAdUnitID = normalizedString(
            resolvedBundle.object(forInfoDictionaryKey: infoDictionarySaveInterstitialAdUnitIDKey) as? String
        ) ?? sampleInterstitialAdUnitID
        let rewardedExportAdUnitID = normalizedString(
            resolvedBundle.object(forInfoDictionaryKey: infoDictionaryRewardedExportAdUnitIDKey) as? String
        ) ?? sampleRewardedExportAdUnitID

        return AdMobRuntimeConfiguration(
            applicationID: applicationID,
            homeBannerAdUnitID: homeBannerAdUnitID,
            saveInterstitialAdUnitID: saveInterstitialAdUnitID,
            rewardedExportAdUnitID: rewardedExportAdUnitID
        )
    }

    nonisolated static func normalizedString(_ value: String?) -> String? {
        guard let trimmedValue = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmedValue.isEmpty else {
            return nil
        }
        return trimmedValue
    }
}

private final class BundleToken {}
