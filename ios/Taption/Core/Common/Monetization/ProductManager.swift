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
        return state.isEntitled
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
        let storedSurfaceMode = defaults.string(forKey: StorageKey.surfaceMode)
            .flatMap(ProductSurfaceMode.init(rawValue:))
        let isRunningTests = NSClassFromString("XCTestCase") != nil
            || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        return ProductSurfaceGatingPolicy.resolvedSurfaceMode(
            appEnvironment: appEnvironment,
            storedSurfaceMode: storedSurfaceMode,
            isRunningTests: isRunningTests
        )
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
        ProductSurfaceGatingPolicy.shouldShowFeature(
            feature,
            surfaceMode: surfaceMode,
            isInternalBuild: appEnvironment.isInternalBuild
        )
    }
}
