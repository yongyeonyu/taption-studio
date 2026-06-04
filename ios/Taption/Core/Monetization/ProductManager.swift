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
}

@MainActor
final class ProductManager {
    private enum StorageKey {
        static let surfaceMode = "internal.product_surface_mode"
    }

    private let appEnvironment: AppEnvironment
    private let defaults: UserDefaults

    private(set) var surfaceMode: ProductSurfaceMode

    init(
        appEnvironment: AppEnvironment = .current,
        defaults: UserDefaults = .standard
    ) {
        self.appEnvironment = appEnvironment
        self.defaults = defaults
        if let forced = appEnvironment.launchArguments.forcedProductSurfaceMode {
            surfaceMode = forced
        } else if appEnvironment.isInternalBuild,
                  let stored = defaults.string(forKey: StorageKey.surfaceMode),
                  let restored = ProductSurfaceMode(rawValue: stored) {
            surfaceMode = restored
        } else {
            surfaceMode = Self.defaultSurfaceMode(for: appEnvironment)
        }
    }

    var internalBuildConfiguration: InternalBuildConfiguration? {
        guard appEnvironment.isInternalBuild else { return nil }
        return InternalBuildConfiguration(
            productSurfaceMode: surfaceMode,
            accessMode: .free
        )
    }

    func updateSurfaceMode(_ mode: ProductSurfaceMode) {
        guard appEnvironment.isInternalBuild else { return }
        surfaceMode = mode
        defaults.set(mode.rawValue, forKey: StorageKey.surfaceMode)
    }

    func resetToChannelDefaults() {
        guard appEnvironment.isInternalBuild else { return }
        let defaultMode = Self.defaultSurfaceMode(for: appEnvironment)
        surfaceMode = defaultMode
        defaults.set(defaultMode.rawValue, forKey: StorageKey.surfaceMode)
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
             .iconAlignment:
            return surfaceMode == .beta
        }
    }

    private static func defaultSurfaceMode(for appEnvironment: AppEnvironment) -> ProductSurfaceMode {
        appEnvironment.isInternalBuild ? .beta : .release
    }
}
