import SwiftUI
import TaptionThemeKit

/// English source titles of the breakdown lines; the card localizes them.
nonisolated enum StorageBreakdownPresentation {
    static func titleSource(for entry: AppStorageBreakdownEntry) -> String {
        switch entry.kind {
        case .appBundle: return AppUIStrings.settingsStorageBreakdownAppTitle
        case .model: return entry.modelName ?? entry.id
        case .modelSupport: return AppUIStrings.settingsStorageBreakdownModelSupportTitle
        case .coreMLCache: return AppUIStrings.settingsStorageBreakdownCoreMLCacheTitle
        case .caches: return AppUIStrings.settingsStorageBreakdownCachesTitle
        case .temporaryFiles: return AppUIStrings.settingsTemporaryStorageTitle
        case .documents: return AppUIStrings.settingsStorageBreakdownDocumentsTitle
        case .otherData: return AppUIStrings.settingsStorageBreakdownOtherTitle
        }
    }

    static func byteText(_ byteCount: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file)
    }
}

/// Changes when a cache is cleared or a model is installed or deleted.
struct StorageBreakdownRefreshToken: Equatable {
    let temporaryWorkspaceUsage: TaptionTemporaryWorkspaceUsage
    let whisperModelStorageSummary: WhisperModelStorageSummary
    /// Not the download progress: that would restart the scan on every tick.
    let isLocalModelInstalled: Bool
}

/// Settings > System card that lists what the app stores, line by line
/// (STRGBD1206). `refreshToken` changes whenever a cache is cleared or a model
/// is installed or deleted, which measures again.
struct StorageBreakdownCard<Header: View, Token: Equatable>: View {
    let refreshToken: Token
    let header: Header

    @StateObject private var coordinator = StorageBreakdownCoordinator()
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    init(refreshToken: Token, @ViewBuilder header: () -> Header) {
        self.refreshToken = refreshToken
        self.header = header()
    }

    var body: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                HStack(alignment: .top, spacing: TaptionDesignMetrics.compactSpacing) {
                    header
                    Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                    Text(totalText)
                        .font(.system(
                            size: TaptionTypographyMetrics.timecodeFontSize,
                            weight: .semibold,
                            design: .monospaced
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .multilineTextAlignment(.trailing)
                        .accessibilityIdentifier("label.settings.storage_breakdown.total")
                }
                ForEach(coordinator.breakdown.entries) { entry in
                    HStack(alignment: .firstTextBaseline, spacing: TaptionDesignMetrics.compactSpacing) {
                        Text(appUILocalization.text(
                            StorageBreakdownPresentation.titleSource(for: entry)
                        ))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .regular
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: TaptionDesignMetrics.compactSpacing)
                        Text(StorageBreakdownPresentation.byteText(entry.byteCount))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .regular,
                                design: .monospaced
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("label.settings.storage_breakdown.\(entry.id)")
                }
            }
        }
        .task(id: refreshToken) {
            coordinator.refresh()
        }
    }

    private var totalText: String {
        if coordinator.breakdown.entries.isEmpty {
            return appUILocalization.text(AppUIStrings.settingsStorageBreakdownMeasuringTitle)
        }
        return appUILocalization.text(
            AppUIStrings.settingsStorageBreakdownTotalTemplate,
            replacements: [
                "{bytes}": StorageBreakdownPresentation.byteText(
                    coordinator.breakdown.totalByteCount
                )
            ]
        )
    }
}
