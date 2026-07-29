import Foundation

enum PaidPublicReleasePolicy {
    nonisolated static let isPaidUpfrontApp = true
    nonisolated static let includesOnDeviceRecognition = true
    nonisolated static let releaseAllowsAdSurfaces = false
    nonisolated static let releaseAllowsRemoveAdsProductSurface = false
    nonisolated static let releaseAllowsAdConsentSurfaces = false
}

enum ProductFeature: String, CaseIterable, Sendable {
    case internalSettings = "internal_settings"
    case voiceTools = "voice_tools"
    case finalCutProjectExport = "final_cut_project_export"
    case lumaTools = "luma_tools"
    case videoWithSubtitlesExport = "video_with_subtitles_export"
    case customFontImport = "custom_font_import"
    case speakerSettings = "speaker_settings"
    case iconAlignment = "icon_alignment"
    
    // Merged PremiumFeature cases
    case speechRecognition = "speech_recognition"
    case subtitleVideoExport = "subtitle_video_export"
}

typealias PremiumFeature = ProductFeature

extension ProductFeature {
    var symbolName: String {
        switch self {
        case .speakerSettings:
            return "person.crop.circle.badge.plus"
        case .speechRecognition:
            return "waveform.and.mic"
        case .subtitleVideoExport:
            return "film.stack"
        case .videoWithSubtitlesExport:
            return "film"
        case .finalCutProjectExport:
            return "square.and.arrow.up.on.square"
        case .lumaTools:
            return "square.stack.3d.up"
        case .customFontImport:
            return "textformat"
        default:
            return "questionmark.circle"
        }
    }

    var accessibilityIdentifier: String {
        "popup.premium.\(rawValue)"
    }
}

@MainActor
final class ProductManager {
    private let appEnvironment: AppEnvironment

    var surfaceMode: ProductSurfaceMode {
        guard appEnvironment.supportsInternalBuildControls else {
            return .release
        }
        if let forced = appEnvironment.launchArguments.forcedProductSurfaceMode {
            return forced
        }
        let isRunningTests = NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        return isRunningTests ? .beta : .release
    }

    init(
        appEnvironment: AppEnvironment = .current,
        defaults: UserDefaults = .standard
    ) {
        self.appEnvironment = appEnvironment
        _ = defaults
    }

    var internalBuildConfiguration: InternalBuildConfiguration? {
        guard appEnvironment.supportsInternalBuildControls else { return nil }
        return InternalBuildConfiguration(
            productSurfaceMode: surfaceMode
        )
    }

    var featureAccessSnapshot: FeatureAccessSnapshot {
        // Paid app — no free/paid tiering (owner 2026-07-21). These tools were
        // beta-gated (`surfaceMode == .beta`), hidden in every normal .release run;
        // `isPremiumActive` is already always true, so the beta gate was the only
        // thing hiding them. Ship them all enabled. (`internalSettings` stays
        // build-scoped — it's a dev diagnostic surface, not a paid feature. Since
        // admin mode was removed it keys off the compile-time channel alone, so an
        // App Store build can never reach it.)
        return FeatureAccessSnapshot(
            internalSettings: appEnvironment.supportsInternalBuildControls ? .enabled : .hidden,
            voiceTools: .enabled,
            finalCutProjectExport: .enabled,
            lumaTools: .enabled,
            videoWithSubtitlesExport: .enabled,
            customFontImport: .enabled,
            speakerSettings: .enabled,
            iconAlignment: .enabled
        )
    }
}
