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

@MainActor
final class ProductManager {
    private let appEnvironment: AppEnvironment

    var surfaceMode: ProductSurfaceMode {
        guard appEnvironment.isInternalBuild else {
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
        guard appEnvironment.isInternalBuild else { return nil }
        return InternalBuildConfiguration(
            productSurfaceMode: surfaceMode
        )
    }

    var featureAccessSnapshot: FeatureAccessSnapshot {
        let exposesBetaTools = surfaceMode == .beta
        return FeatureAccessSnapshot(
            internalSettings: appEnvironment.isInternalBuild ? .enabled : .hidden,
            voiceTools: exposesBetaTools ? .enabled : .hidden,
            finalCutProjectExport: exposesBetaTools ? .enabled : .hidden,
            lumaTools: exposesBetaTools ? .enabled : .hidden,
            videoWithSubtitlesExport: exposesBetaTools ? .enabled : .hidden,
            customFontImport: exposesBetaTools ? .enabled : .hidden,
            speakerSettings: exposesBetaTools ? .enabled : .hidden,
            iconAlignment: .enabled
        )
    }
}
