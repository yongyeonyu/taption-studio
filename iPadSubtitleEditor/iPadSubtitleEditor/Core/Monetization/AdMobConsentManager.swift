import Combine
import Foundation
#if canImport(GoogleMobileAds)
import GoogleMobileAds
#endif
#if canImport(UserMessagingPlatform)
import UserMessagingPlatform
#endif

@MainActor
final class AdMobConsentManager: ObservableObject {
    static let shared = AdMobConsentManager()

    @Published private(set) var canRequestAds = false
    @Published private(set) var isPrivacyOptionsRequired = false
    @Published private(set) var lastErrorDescription: String?

    private var didRequestConsentInfo = false
    private var didStartMobileAds = false

    private init() {}

    func refreshConsentStatusIfNeeded() {
        guard !didRequestConsentInfo else { return }
        didRequestConsentInfo = true
        refreshConsentStatus()
    }

    func refreshConsentStatus() {
        #if canImport(UserMessagingPlatform) && canImport(GoogleMobileAds)
        lastErrorDescription = nil

        let parameters = RequestParameters()
        ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error {
                    self.lastErrorDescription = error.localizedDescription
                    self.updatePublishedState()
                    self.startMobileAdsIfAllowed()
                    return
                }

                self.updatePublishedState()
                self.startMobileAdsIfAllowed()

                do {
                    try await ConsentForm.loadAndPresentIfRequired(from: nil)
                } catch {
                    self.lastErrorDescription = error.localizedDescription
                }
                self.updatePublishedState()
                self.startMobileAdsIfAllowed()
            }
        }
        #else
        canRequestAds = false
        isPrivacyOptionsRequired = false
        #endif
    }

    func presentPrivacyOptionsForm() {
        #if canImport(UserMessagingPlatform)
        guard isPrivacyOptionsRequired else { return }
        lastErrorDescription = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await ConsentForm.presentPrivacyOptionsForm(from: nil)
            } catch {
                self.lastErrorDescription = error.localizedDescription
            }
            self.updatePublishedState()
            self.startMobileAdsIfAllowed()
        }
        #endif
    }

    private func updatePublishedState() {
        #if canImport(UserMessagingPlatform)
        canRequestAds = ConsentInformation.shared.canRequestAds
        isPrivacyOptionsRequired = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        #else
        canRequestAds = false
        isPrivacyOptionsRequired = false
        #endif
    }

    private func startMobileAdsIfAllowed() {
        #if canImport(GoogleMobileAds)
        guard canRequestAds, !didStartMobileAds else { return }
        didStartMobileAds = true
        MobileAds.shared.start()
        #endif
    }
}
