import Foundation

struct AdMobRuntimeConfiguration: Equatable, Sendable {
    nonisolated static let infoDictionaryAppIDKey = "GADApplicationIdentifier"
    nonisolated static let infoDictionaryHomeBannerAdUnitIDKey = "TaptionHomeBannerAdUnitID"
    nonisolated static let infoDictionarySaveInterstitialAdUnitIDKey = "TaptionSaveInterstitialAdUnitID"
    nonisolated static let sampleApplicationID = "ca-app-pub-3940256099942544~1458002511"
    nonisolated static let sampleAdaptiveBannerAdUnitID = "ca-app-pub-3940256099942544/2435281174"
    nonisolated static let sampleInterstitialAdUnitID = "ca-app-pub-3940256099942544/4411468910"

    let applicationID: String
    let homeBannerAdUnitID: String
    let saveInterstitialAdUnitID: String

    nonisolated var usesSampleApplicationID: Bool {
        applicationID == Self.sampleApplicationID
    }

    nonisolated var usesSampleHomeBannerAdUnitID: Bool {
        homeBannerAdUnitID == Self.sampleAdaptiveBannerAdUnitID
    }

    nonisolated var usesSampleSaveInterstitialAdUnitID: Bool {
        saveInterstitialAdUnitID == Self.sampleInterstitialAdUnitID
    }

    nonisolated static func current(bundle: Bundle = Bundle(for: BundleToken.self)) -> AdMobRuntimeConfiguration {
        let applicationID = normalizedString(
            bundle.object(forInfoDictionaryKey: infoDictionaryAppIDKey) as? String
        ) ?? sampleApplicationID
        let homeBannerAdUnitID = normalizedString(
            bundle.object(forInfoDictionaryKey: infoDictionaryHomeBannerAdUnitIDKey) as? String
        ) ?? sampleAdaptiveBannerAdUnitID
        let saveInterstitialAdUnitID = normalizedString(
            bundle.object(forInfoDictionaryKey: infoDictionarySaveInterstitialAdUnitIDKey) as? String
        ) ?? sampleInterstitialAdUnitID

        return AdMobRuntimeConfiguration(
            applicationID: applicationID,
            homeBannerAdUnitID: homeBannerAdUnitID,
            saveInterstitialAdUnitID: saveInterstitialAdUnitID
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
