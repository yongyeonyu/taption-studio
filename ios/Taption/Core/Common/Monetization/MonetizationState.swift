import Foundation

enum MonetizationPlan: String, Codable, CaseIterable, Sendable {
    case free
    case removeAds = "remove_ads"
}

enum MonetizationEntitlement: String, Codable, CaseIterable, Sendable {
    case removeAds = "remove_ads"
}

enum MonetizationEntitlementStatus: String, Codable, CaseIterable, Sendable {
    case inactive
    case pending
    case active
    case revoked

    nonisolated var removesAds: Bool {
        self == .active
    }
}

enum MonetizationStateSource: String, Codable, CaseIterable, Sendable {
    case defaultFree = "default_free"
    case paidUpfrontApp = "paid_upfront_app"
    case storeKit = "storekit"
    case restoredPurchase = "restored_purchase"
    case testOverride = "test_override"
}

struct MonetizationState: Equatable, Codable, Sendable {
    var removeAdsStatus: MonetizationEntitlementStatus
    var source: MonetizationStateSource

    nonisolated init(
        removeAdsStatus: MonetizationEntitlementStatus = .inactive,
        source: MonetizationStateSource = .defaultFree
    ) {
        self.removeAdsStatus = removeAdsStatus
        self.source = source
    }

    nonisolated static let free = MonetizationState()
    nonisolated static let removeAdsActive = MonetizationState(
        removeAdsStatus: .active,
        source: .storeKit
    )
    nonisolated static let paidUpfrontActive = MonetizationState(
        removeAdsStatus: .active,
        source: .paidUpfrontApp
    )

    nonisolated var plan: MonetizationPlan {
        removeAdsStatus.removesAds ? .removeAds : .free
    }

    nonisolated var purchaseStateForLogging: String {
        plan.rawValue
    }

    nonisolated var removesAds: Bool {
        removeAdsStatus.removesAds
    }

    nonisolated func updatingRemoveAdsStatus(
        _ status: MonetizationEntitlementStatus,
        source newSource: MonetizationStateSource
    ) -> MonetizationState {
        MonetizationState(removeAdsStatus: status, source: newSource)
    }

    nonisolated static func debugPremiumOverride(
        from environment: [String: String]
    ) -> MonetizationState? {
#if DEBUG
        guard let rawValue = environment["AISS_DEBUG_PREMIUM_OVERRIDE"]?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(),
              !rawValue.isEmpty else {
            return nil
        }

        switch rawValue {
        case "premium", "paid", "pro", "on", "1", "true":
            return MonetizationState(
                removeAdsStatus: .active,
                source: .testOverride
            )
        case "free", "off", "0", "false":
            return MonetizationState(
                removeAdsStatus: .inactive,
                source: .testOverride
            )
        default:
            return nil
        }
#else
        return nil
#endif
    }
}

enum FirstPublicReleasePolicy {
    nonisolated static let isPaidUpfrontApp = true
    nonisolated static let includesOnDeviceRecognition = true
    nonisolated static let releaseAllowsAdSurfaces = false
    nonisolated static let releaseAllowsRemoveAdsProductSurface = false
    nonisolated static let releaseAllowsAdConsentSurfaces = false

    nonisolated static func resolvedMonetizationState(
        from state: MonetizationState,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isRunningTests: Bool? = nil
    ) -> MonetizationState {
        let runningTests = isRunningTests ?? self.isRunningTests(environment: environment)
        guard isPaidUpfrontApp, !runningTests else {
            return state
        }
        return .paidUpfrontActive
    }

    nonisolated static func allowsAdSurfaces(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isRunningTests: Bool? = nil
    ) -> Bool {
        (isRunningTests ?? self.isRunningTests(environment: environment)) || releaseAllowsAdSurfaces
    }

    nonisolated static func allowsRemoveAdsProductSurface(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isRunningTests: Bool? = nil
    ) -> Bool {
        (isRunningTests ?? self.isRunningTests(environment: environment)) || releaseAllowsRemoveAdsProductSurface
    }

    nonisolated static func allowsAdConsentSurfaces(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isRunningTests: Bool? = nil
    ) -> Bool {
        (isRunningTests ?? self.isRunningTests(environment: environment)) || releaseAllowsAdConsentSurfaces
    }

    nonisolated static func isRunningTests(environment: [String: String]) -> Bool {
        let processEnvironment = ProcessInfo.processInfo.environment
        return environment["XCTestConfigurationFilePath"] != nil
            || environment["AISS_PRELOAD_LOCAL_FIXTURE"] == "1"
            || environment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil
            || processEnvironment["XCTestConfigurationFilePath"] != nil
            || processEnvironment["AISS_PRELOAD_LOCAL_FIXTURE"] == "1"
            || processEnvironment["AISS_DISABLE_PLAYER_FOR_UI_TESTS"] != nil
    }
}

enum MonetizationAdPlacement: String, Codable, CaseIterable, Sendable {
    case appLaunchInterstitial = "app_launch_interstitial"
    case homeBanner = "home_banner"
    case helpBanner = "help_banner"
    case srtExport = "srt_export"
    case videoExport = "video_export"
    case subtitleVideoExport = "subtitle_video_export"
    case sessionExit = "session_exit"

    nonisolated var isExportGate: Bool {
        switch self {
        case .srtExport, .videoExport, .subtitleVideoExport:
            return true
        case .appLaunchInterstitial, .homeBanner, .helpBanner, .sessionExit:
            return false
        }
    }

    nonisolated var isPersistentBanner: Bool {
        switch self {
        case .homeBanner, .helpBanner:
            return true
        case .appLaunchInterstitial, .srtExport, .videoExport, .subtitleVideoExport, .sessionExit:
            return false
        }
    }
}

enum ExportOutputKind: String, Codable, CaseIterable, Sendable {
    case srtDocument = "srt_document"
    case video = "video"
    case subtitleVideo = "subtitle_video"

    nonisolated var adPlacement: MonetizationAdPlacement {
        switch self {
        case .srtDocument:
            return .srtExport
        case .video:
            return .videoExport
        case .subtitleVideo:
            return .subtitleVideoExport
        }
    }

    nonisolated var loggingMode: String {
        switch self {
        case .srtDocument:
            return "srt"
        case .video:
            return "video"
        case .subtitleVideo:
            return "subtitle_video"
        }
    }
}

enum MonetizationAdFormat: String, Codable, CaseIterable, Sendable {
    case none
    case banner
    case shortInterstitial = "short_interstitial"
    case rewardedThirtySeconds = "rewarded_30s"

    nonisolated var requiredWatchSeconds: Int? {
        switch self {
        case .rewardedThirtySeconds:
            return 30
        case .none, .banner, .shortInterstitial:
            return nil
        }
    }
}

struct MonetizationAdDecision: Equatable, Codable, Sendable {
    let placement: MonetizationAdPlacement
    let purchaseState: String
    let shouldShowAd: Bool
    let format: MonetizationAdFormat
    let requiredWatchSeconds: Int?
    let reason: String
}

enum PlannedPremiumFeatureTier: String, Codable, CaseIterable, Sendable {
    case pro
}

struct SpeechAutoCaptionAccessDecision: Equatable, Codable, Sendable {
    let purchaseState: String
    let isAvailableInCurrentBuild: Bool
    let includedInRemoveAds: Bool
    let futureTier: PlannedPremiumFeatureTier?
    let reason: String
}

enum SpeechAutoCaptionMonetizationPolicy {
    nonisolated static func decision(for state: MonetizationState) -> SpeechAutoCaptionAccessDecision {
        SpeechAutoCaptionAccessDecision(
            purchaseState: state.purchaseStateForLogging,
            isAvailableInCurrentBuild: PremiumFeatureAccessPolicy.isUnlocked(.speechRecognition, state: state),
            includedInRemoveAds: true,
            futureTier: nil,
            reason: PremiumFeatureAccessPolicy.isUnlocked(.speechRecognition, state: state)
                ? "premium_active"
                : "premium_required"
        )
    }
}

enum ExportMonetizationPolicy {
    nonisolated static func decision(
        for output: ExportOutputKind,
        state: MonetizationState
    ) -> MonetizationAdDecision {
        MonetizationPolicy.decision(for: output.adPlacement, state: state)
    }

    nonisolated static func request(
        for output: ExportOutputKind,
        state: MonetizationState
    ) -> AdMobAdapterRequest {
        AdMobAdUnitCatalog.request(
            for: decision(for: output, state: state),
            context: output.loggingMode
        )
    }
}

enum MonetizationPolicy {
    nonisolated static func decision(
        for placement: MonetizationAdPlacement,
        state: MonetizationState
    ) -> MonetizationAdDecision {
        if state.removesAds {
            return MonetizationAdDecision(
                placement: placement,
                purchaseState: state.purchaseStateForLogging,
                shouldShowAd: false,
                format: .none,
                requiredWatchSeconds: nil,
                reason: "remove_ads_active"
            )
        }

        let format = freePlanFormat(for: placement)
        return MonetizationAdDecision(
            placement: placement,
            purchaseState: state.purchaseStateForLogging,
            shouldShowAd: format != .none,
            format: format,
            requiredWatchSeconds: format.requiredWatchSeconds,
            reason: "free_plan"
        )
    }

    nonisolated static func freePlanFormat(for placement: MonetizationAdPlacement) -> MonetizationAdFormat {
        switch placement {
        case .appLaunchInterstitial:
            return .shortInterstitial
        case .srtExport:
            return .shortInterstitial
        case .homeBanner, .helpBanner:
            return .banner
        case .videoExport, .subtitleVideoExport:
            return .rewardedThirtySeconds
        case .sessionExit:
            return .shortInterstitial
        }
    }
}
