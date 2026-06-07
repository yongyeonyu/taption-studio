import Foundation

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

enum PremiumFeatureAccessPolicy {
    nonisolated static func isUnlocked(
        _ feature: ProductFeature,
        state: MonetizationState
    ) -> Bool {
        return state.removesAds
    }
}

@MainActor
final class ProductManager {
    private enum StorageKey {
        static let surfaceMode = "internal.product_surface_mode"
    }

    private let appEnvironment: AppEnvironment
    private let defaults: UserDefaults

    var surfaceMode: ProductSurfaceMode {
        guard appEnvironment.isInternalBuild else {
            return .release
        }
        if let forced = appEnvironment.launchArguments.forcedProductSurfaceMode {
            return forced
        }
        if let stored = defaults.string(forKey: StorageKey.surfaceMode),
           let restored = ProductSurfaceMode(rawValue: stored) {
            return restored
        }
        if NSClassFromString("XCTestCase") != nil || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return .beta
        }
        return .release
    }

    init(
        appEnvironment: AppEnvironment = .current,
        defaults: UserDefaults = .standard
    ) {
        self.appEnvironment = appEnvironment
        self.defaults = defaults
    }

    var internalBuildConfiguration: InternalBuildConfiguration? {
        guard appEnvironment.isInternalBuild else { return nil }
        let accessMode: InternalAccessMode
        if let forced = appEnvironment.launchArguments.forcedAccessMode {
            accessMode = forced
        } else if let stored = defaults.string(forKey: "internal.access_mode"),
                  let restored = InternalAccessMode(rawValue: stored) {
            accessMode = restored
        } else {
            accessMode = .free
        }
        return InternalBuildConfiguration(
            productSurfaceMode: surfaceMode,
            accessMode: accessMode
        )
    }

    func updateSurfaceMode(_ mode: ProductSurfaceMode) {
        guard appEnvironment.isInternalBuild else { return }
        defaults.set(mode.rawValue, forKey: StorageKey.surfaceMode)
    }

    func resetToChannelDefaults() {
        defaults.removeObject(forKey: StorageKey.surfaceMode)
    }

    func isFeatureVisible(_ feature: ProductFeature) -> Bool {
        switch feature {
        case .internalSettings:
            return appEnvironment.isInternalBuild
        case .voiceTools,
             .finalCutProjectExport,
             .lumaTools,
             .videoWithSubtitlesExport,
             .customFontImport,
             .speakerSettings,
             .iconAlignment,
             .speechRecognition,
             .subtitleVideoExport:
            return surfaceMode == .beta
        }
    }
}
