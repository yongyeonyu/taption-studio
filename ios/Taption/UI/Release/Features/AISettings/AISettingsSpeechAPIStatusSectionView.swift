import SwiftUI

/// AITAB1213: the AI API Connection sub-tab. Read-only: it reports which
/// speech APIs are connected, with the readiness the Auto Caption list uses.
/// Keys are entered in the API Keys sub-tab; nothing is chosen here.
struct AISettingsSpeechAPIStatusSectionView: View {
    var status: () -> SpeechRecognitionOptionalEngineStatus = { .current }

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var rows: [AISettingsSpeechAPIRow] = []

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(
                title: appUILocalization.text(AppUIStrings.settingsAISpeechAPISectionTitle)
            )

            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    ForEach(rows) { row in
                        HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.rowSpacing) {
                            Text(verbatim: row.engine.serviceName)
                                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                            Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                            Text(appUILocalization.text(row.statusSource))
                                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                                .foregroundStyle(
                                    row.isConnected
                                        ? editorInterfaceSettings.palette.accentPrimary
                                        : editorInterfaceSettings.palette.mutedText
                                )
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("row.settings.ai.speech_api.\(row.id)")
                    }

                    Text(appUILocalization.text(AppUIStrings.settingsAISpeechAPIListDetail))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.speech_api")
        .onAppear(perform: refresh)
        // A key checked or removed in another sub-tab changes the flag.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        let current = AISettingsSpeechAPIRow.rows(status: status())
        if current != rows { rows = current }
    }
}
