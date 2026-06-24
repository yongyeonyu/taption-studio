import Foundation

nonisolated enum AdMobAdapterProvider: String, Codable, CaseIterable, Sendable {
    case placeholder
    case admob
}

nonisolated enum AdMobAdapterResultStatus: String, Codable, CaseIterable, Sendable {
    case skipped
    case ready
    case completed
    case unavailable
    case failed
}

nonisolated struct AdMobAdapterAdUnit: Equatable, Codable, Sendable {
    let placement: MonetizationAdPlacement
    let format: MonetizationAdFormat
    let adUnitID: String
    let provider: AdMobAdapterProvider
    let isTestUnit: Bool
}

nonisolated struct AdMobAdapterRequest: Equatable, Codable, Sendable {
    let placement: MonetizationAdPlacement
    let purchaseState: String
    let format: MonetizationAdFormat
    let requiredWatchSeconds: Int?
    let shouldShowAd: Bool
    let adUnit: AdMobAdapterAdUnit?
    let context: String

    nonisolated init(
        decision: MonetizationAdDecision,
        adUnit: AdMobAdapterAdUnit?,
        context: String
    ) {
        self.placement = decision.placement
        self.purchaseState = decision.purchaseState
        self.format = decision.format
        self.requiredWatchSeconds = decision.requiredWatchSeconds
        self.shouldShowAd = decision.shouldShowAd
        self.adUnit = decision.shouldShowAd ? adUnit : nil
        self.context = context
    }
}

nonisolated struct AdMobAdapterResult: Equatable, Codable, Sendable {
    nonisolated static let duplicateFullScreenAdMessage = "Full-screen ad presentation is already active."

    let status: AdMobAdapterResultStatus
    let provider: AdMobAdapterProvider
    let placement: MonetizationAdPlacement
    let format: MonetizationAdFormat
    let adUnitID: String
    let requiredWatchSeconds: Int?
    let message: String

    nonisolated var adAllowedToContinue: Bool {
        switch status {
        case .skipped, .completed:
            return true
        case .ready, .unavailable, .failed:
            return false
        }
    }
}

struct HomeBannerAdPresentation: Equatable, Sendable {
    let isVisible: Bool
    let placement: MonetizationAdPlacement
    let purchaseState: String
    let format: MonetizationAdFormat
    let adUnitID: String
    let provider: AdMobAdapterProvider
    let isTestUnit: Bool

    nonisolated var accessibilityValue: String {
        if isVisible {
            return "\(placement.rawValue) | \(format.rawValue) | \(purchaseState) | \(provider.rawValue) | \(adUnitID)"
        }
        return "\(placement.rawValue) | hidden | \(purchaseState)"
    }

    nonisolated static func presentation(for state: MonetizationState) -> HomeBannerAdPresentation {
        let decision = MonetizationPolicy.decision(for: .homeBanner, state: state)
        let request = AdMobAdUnitCatalog.request(for: decision, context: "home")
        let adUnitID = request.adUnit?.adUnitID ?? ""

        return HomeBannerAdPresentation(
            isVisible: decision.shouldShowAd && decision.format == .banner && !adUnitID.isEmpty,
            placement: decision.placement,
            purchaseState: decision.purchaseState,
            format: decision.format,
            adUnitID: adUnitID,
            provider: request.adUnit?.provider ?? .placeholder,
            isTestUnit: request.adUnit?.isTestUnit ?? false
        )
    }
}

struct ExportAdGatePresentation: Equatable, Sendable {
    let placement: MonetizationAdPlacement
    let purchaseState: String
    let format: MonetizationAdFormat
    let requiredWatchSeconds: Int?
    let adUnitID: String
    let changedSubtitleCount: Int
    let textChangeCount: Int
    let timingChangeCount: Int
    let currentFilename: String
    let saveAsFilename: String

    nonisolated var accessibilityValue: String {
        [
            placement.rawValue,
            purchaseState,
            "changed=\(changedSubtitleCount)",
            "text=\(textChangeCount)",
            "timing=\(timingChangeCount)",
            currentFilename,
            saveAsFilename
        ].joined(separator: " | ")
    }

    nonisolated static func presentation(
        for request: AdMobAdapterRequest,
        changedSubtitleCount: Int,
        textChangeCount: Int,
        timingChangeCount: Int,
        currentFilename: String,
        saveAsFilename: String
    ) -> ExportAdGatePresentation {
        return ExportAdGatePresentation(
            placement: request.placement,
            purchaseState: request.purchaseState,
            format: request.format,
            requiredWatchSeconds: request.requiredWatchSeconds,
            adUnitID: request.adUnit?.adUnitID ?? "",
            changedSubtitleCount: changedSubtitleCount,
            textChangeCount: textChangeCount,
            timingChangeCount: timingChangeCount,
            currentFilename: currentFilename,
            saveAsFilename: saveAsFilename
        )
    }
}

protocol AdMobAdServing: Sendable {
    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult
    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult
    nonisolated func cancelActiveAdPresentation(
        placement: MonetizationAdPlacement,
        context: String
    ) async
}

extension AdMobAdServing {
    nonisolated func cancelActiveAdPresentation(
        placement: MonetizationAdPlacement,
        context: String
    ) async {
        _ = placement
        _ = context
    }
}

enum AdMobAdUnitCatalog {
    private nonisolated static var isRunningUITests: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" || env["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil
    }

    nonisolated static func homeBannerUnit() -> AdMobAdapterAdUnit {
        let configuration = AdMobRuntimeConfiguration.current()
        return AdMobAdapterAdUnit(
            placement: .homeBanner,
            format: .banner,
            adUnitID: configuration.homeBannerAdUnitID,
            provider: isRunningUITests ? .placeholder : .admob,
            isTestUnit: configuration.usesSampleHomeBannerAdUnitID
        )
    }

    nonisolated static func interstitialUnit(
        for placement: MonetizationAdPlacement
    ) -> AdMobAdapterAdUnit {
        let configuration = AdMobRuntimeConfiguration.current()
        return AdMobAdapterAdUnit(
            placement: placement,
            format: .shortInterstitial,
            adUnitID: configuration.saveInterstitialAdUnitID,
            provider: isRunningUITests ? .placeholder : .admob,
            isTestUnit: configuration.usesSampleSaveInterstitialAdUnitID
        )
    }

    nonisolated static func rewardedUnit(
        for placement: MonetizationAdPlacement
    ) -> AdMobAdapterAdUnit {
        let configuration = AdMobRuntimeConfiguration.current()
        return AdMobAdapterAdUnit(
            placement: placement,
            format: .rewardedThirtySeconds,
            adUnitID: configuration.rewardedExportAdUnitID,
            provider: isRunningUITests ? .placeholder : .admob,
            isTestUnit: configuration.usesSampleRewardedExportAdUnitID
        )
    }

    nonisolated static func placeholderUnit(for placement: MonetizationAdPlacement) -> AdMobAdapterAdUnit {
        let format = MonetizationPolicy.freePlanFormat(for: placement)
        return AdMobAdapterAdUnit(
            placement: placement,
            format: format,
            adUnitID: "test.\(placement.rawValue).\(format.rawValue)",
            provider: .placeholder,
            isTestUnit: true
        )
    }

    nonisolated static func request(
        for decision: MonetizationAdDecision,
        context: String
    ) -> AdMobAdapterRequest {
                let adUnit: AdMobAdapterAdUnit?
        switch decision.placement {
        case .homeBanner:
            adUnit = homeBannerUnit()
        case .appLaunchInterstitial, .srtExport, .autosaveRecovery, .sessionExit:
            adUnit = interstitialUnit(for: decision.placement)
        case .helpBanner:
            adUnit = placeholderUnit(for: decision.placement)
        case .videoExport, .subtitleVideoExport:
            adUnit = rewardedUnit(for: decision.placement)
        }

        return AdMobAdapterRequest(
            decision: decision,
            adUnit: adUnit,
            context: context
        )
    }
}

struct DefaultAdMobAdapter: AdMobAdServing {
    private let placeholder = PlaceholderAdMobAdapter()
    private let rewarded = LiveRewardedAdCoordinator.shared
    private let fullScreenGate = FullScreenAdPresentationGate.shared

    nonisolated init() {}

    private nonisolated var isRunningUITests: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["AISS_PRELOAD_LOCAL_FIXTURE"] == "1" || env["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        #if canImport(GoogleMobileAds)
        if !isRunningUITests,
           request.adUnit?.provider == .admob,
           request.format == .rewardedThirtySeconds {
            return await rewarded.prepare(request)
        }

        if !isRunningUITests,
           request.adUnit?.provider == .admob,
           request.format == .shortInterstitial {
            return await LiveInterstitialAdCoordinator.shared.prepare(request)
        }
        #endif
        return await placeholder.prepareAd(request)
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        #if canImport(GoogleMobileAds)
        if !isRunningUITests,
           request.adUnit?.provider == .admob,
           request.format == .rewardedThirtySeconds {
            guard let token = await fullScreenGate.begin(request) else {
                return Self.duplicateFullScreenResult(for: request)
            }
            let result = await rewarded.show(request)
            await fullScreenGate.end(token, startsCoolOff: result.status == .completed)
            return result
        }

        if !isRunningUITests,
           request.adUnit?.provider == .admob,
           request.format == .shortInterstitial {
            guard let token = await fullScreenGate.begin(request) else {
                return Self.duplicateFullScreenResult(for: request)
            }
            let result = await LiveInterstitialAdCoordinator.shared.show(request)
            await fullScreenGate.end(token, startsCoolOff: result.status == .completed)
            return result
        }
        #endif
        return await placeholder.showAd(request)
    }

    nonisolated func cancelActiveAdPresentation(
        placement: MonetizationAdPlacement,
        context: String
    ) async {
        #if canImport(GoogleMobileAds)
        await LiveInterstitialAdCoordinator.shared.cancelActivePresentation(
            placement: placement,
            context: context
        )
        #else
        _ = placement
        _ = context
        #endif
    }

    private nonisolated static func duplicateFullScreenResult(for request: AdMobAdapterRequest) -> AdMobAdapterResult {
        AdMobAdapterResult(
            status: .failed,
            provider: request.adUnit?.provider ?? .placeholder,
            placement: request.placement,
            format: request.format,
            adUnitID: request.adUnit?.adUnitID ?? "",
            requiredWatchSeconds: request.requiredWatchSeconds,
            message: AdMobAdapterResult.duplicateFullScreenAdMessage
        )
    }
}

actor FullScreenAdPresentationGate {
    nonisolated static let shared = FullScreenAdPresentationGate()
    nonisolated static let defaultReleaseCoolOffSeconds: TimeInterval = 0.5

    struct Token: Equatable, Sendable {
        let id: UUID
        let placement: MonetizationAdPlacement
        let context: String
    }

    private var activeToken: Token?
    private var coolOffUntil: Date?
    private let releaseCoolOffSeconds: TimeInterval

    init(releaseCoolOffSeconds: TimeInterval = FullScreenAdPresentationGate.defaultReleaseCoolOffSeconds) {
        self.releaseCoolOffSeconds = max(0, releaseCoolOffSeconds)
    }

    func begin(_ request: AdMobAdapterRequest) -> Token? {
        let currentDate = Date()
        if let coolOffUntil {
            guard currentDate >= coolOffUntil else { return nil }
            self.coolOffUntil = nil
        }

        guard activeToken == nil else { return nil }
        let token = Token(
            id: UUID(),
            placement: request.placement,
            context: request.context
        )
        activeToken = token
        return token
    }

    func end(_ token: Token, startsCoolOff: Bool = true) {
        guard activeToken == token else { return }
        activeToken = nil
        guard startsCoolOff, releaseCoolOffSeconds > 0 else {
            coolOffUntil = nil
            return
        }
        coolOffUntil = Date().addingTimeInterval(releaseCoolOffSeconds)
    }
}

struct PlaceholderAdMobAdapter: AdMobAdServing {
    nonisolated init() {}

    nonisolated static func immediateShowResult(for request: AdMobAdapterRequest) -> AdMobAdapterResult {
        if !request.shouldShowAd || request.format == .none {
            return result(for: request, status: .skipped, message: "Remove Ads or policy skipped this ad.")
        }
        return result(for: request, status: .completed, message: "Placeholder ad completed.")
    }

    nonisolated func prepareAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        if !request.shouldShowAd || request.format == .none {
            return Self.result(for: request, status: .skipped, message: "Remove Ads or policy skipped this ad.")
        }
        return Self.result(for: request, status: .ready, message: "Placeholder ad prepared.")
    }

    nonisolated func showAd(_ request: AdMobAdapterRequest) async -> AdMobAdapterResult {
        Self.immediateShowResult(for: request)
    }

    private nonisolated static func result(
        for request: AdMobAdapterRequest,
        status: AdMobAdapterResultStatus,
        message: String
    ) -> AdMobAdapterResult {
        AdMobAdapterResult(
            status: status,
            provider: request.adUnit?.provider ?? .placeholder,
            placement: request.placement,
            format: request.format,
            adUnitID: request.adUnit?.adUnitID ?? "",
            requiredWatchSeconds: request.requiredWatchSeconds,
            message: message
        )
    }
}
