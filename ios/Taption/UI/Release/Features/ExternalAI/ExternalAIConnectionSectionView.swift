import SwiftUI

/// The connection section inside the AI settings Providers tab (`FEAT-028`
/// Phase 1). It renders `ExternalAIConnectionCoordinator` state only; the key
/// is typed into a secure field and is never shown back.
struct ExternalAIConnectionSectionView: View {
    @ObservedObject var coordinator: ExternalAIConnectionCoordinator
    /// AITAB1213: the API Keys sub-tab shows the provider's name and its key
    /// card only; the project opt-in stays with the connection section.
    var showsKeyOnly = false

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @ViewBuilder
    var body: some View {
        if showsKeyOnly {
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    ForEach(coordinator.providerRows.filter(\.isEnabled)) { row in
                        providerRow(row)
                    }
                    keyContent
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("group.settings.ai.api_keys.\(coordinator.provider.rawValue)")
        } else {
            connectionSection
        }
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(
                title: text(AppUIStrings.settingsAIConnectionSectionTitle)
            )

            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    detailText(AppUIStrings.settingsAIConnectionSectionDetail)
                    detailText(AppUIStrings.settingsAIConnectionPhaseDetail)

                    ForEach(coordinator.providerRows) { row in
                        providerRow(row)
                    }
                }
            }

            SettingsPopupCard {
                keyContent
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("group.settings.ai.connection.key")

            SettingsPopupCard {
                consentContent
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("group.settings.ai.connection.project_consent")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.connection")
    }

    private func providerRow(_ row: ExternalAIConnectionProviderRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.rowSpacing) {
            Text(text(providerTitleSource(row.id)))
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            Spacer(minLength: TaptionPopupMetrics.rowSpacing)
            Text(text(row.isEnabled ? keyStatusSource : AppUIStrings.settingsAIConnectionComingLaterTitle))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(
                    row.isEnabled && coordinator.hasStoredKey
                        ? editorInterfaceSettings.palette.accentPrimary
                        : editorInterfaceSettings.palette.mutedText
                )
        }
        .taptionDisabledAppearance(!row.isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("row.settings.ai.connection.provider.\(row.id.rawValue)")
    }

    private var keyContent: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            SecureField(
                text(AppUIStrings.settingsAIConnectionKeyFieldTitle),
                text: $coordinator.keyDraft
            )
            .textContentType(.password)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .privacySensitive()
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .settingsPopupValueChrome()
            .accessibilityLabel(text(AppUIStrings.settingsAIConnectionKeyFieldTitle))
            .accessibilityIdentifier("field.settings.ai.connection.key")
            .onSubmit { coordinator.saveKey() }

            detailText(AppUIStrings.settingsAIConnectionKeyStorageDetail)

            if let storedKeyHint = coordinator.storedKeyHint {
                Text(verbatim: storedKeyHint)
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .privacySensitive()
                    .accessibilityIdentifier("label.settings.ai.connection.key_hint")
            }

            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                actionButton(
                    title: coordinator.hasStoredKey
                        ? AppUIStrings.settingsAIConnectionReplaceKeyTitle
                        : AppUIStrings.settingsAIConnectionSaveKeyTitle,
                    identifier: "button.settings.ai.connection.save_key",
                    isProminent: true,
                    isEnabled: coordinator.canSaveKey,
                    action: coordinator.saveKey
                )
                if coordinator.hasStoredKey {
                    actionButton(
                        title: AppUIStrings.settingsAIConnectionDeleteKeyTitle,
                        identifier: "button.settings.ai.connection.delete_key",
                        isProminent: false,
                        isEnabled: true,
                        action: coordinator.deleteKey
                    )
                }
                Spacer(minLength: 0)
            }

            if let keyMessage = coordinator.keyMessage {
                statusLine(keyMessage.settingsMessageSource, isError: true)
                    .accessibilityIdentifier("label.settings.ai.connection.key_message")
            }

            Rectangle()
                .fill(editorInterfaceSettings.palette.divider)
                .frame(height: 1)
                .accessibilityHidden(true)

            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                if coordinator.checkState == .checking {
                    ProgressView()
                        .accessibilityHidden(true)
                    statusLine(AppUIStrings.settingsAIConnectionCheckingMessage, isError: false)
                    Spacer(minLength: 0)
                    actionButton(
                        title: AppUIStrings.commonCancelTitle,
                        identifier: "button.settings.ai.connection.cancel_check",
                        isProminent: false,
                        isEnabled: true,
                        action: coordinator.cancelCheck
                    )
                } else {
                    checkResult
                    Spacer(minLength: 0)
                    actionButton(
                        title: AppUIStrings.settingsAIConnectionCheckTitle,
                        identifier: "button.settings.ai.connection.check",
                        isProminent: false,
                        isEnabled: coordinator.canCheckConnection,
                        action: coordinator.checkConnection
                    )
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("row.settings.ai.connection.check")
        }
    }

    @ViewBuilder
    private var checkResult: some View {
        switch coordinator.checkState {
        case .idle, .checking:
            EmptyView()
        case .connected(let modelID):
            Text(appUILocalization.text(
                AppUIStrings.settingsAIConnectionConnectedTemplate,
                replacements: ["value1": modelID]
            ))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("label.settings.ai.connection.result")
        case .failed(let failure):
            statusLine(failure.settingsMessageSource, isError: true)
                .accessibilityIdentifier("label.settings.ai.connection.result")
        }
    }

    private var consentContent: some View {
        HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(text(AppUIStrings.settingsAIConnectionProjectConsentTitle))
                    .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                detailText(
                    coordinator.projectID == nil
                        ? AppUIStrings.settingsAIConnectionNoProjectMessage
                        : AppUIStrings.settingsAIConnectionProjectConsentDetail
                )
            }
            Spacer(minLength: TaptionPopupMetrics.rowSpacing)
            SettingsPopupToggleControl(
                title: text(AppUIStrings.settingsAIConnectionProjectConsentTitle),
                detail: text(AppUIStrings.settingsAIConnectionProjectConsentDetail),
                isOn: coordinator.isProjectConsentGranted,
                isEnabled: coordinator.projectID != nil,
                accessibilityID: "toggle.settings.ai.connection.project_consent",
                action: {
                    coordinator.setProjectConsent(!coordinator.isProjectConsentGranted)
                }
            )
        }
    }

    private var keyStatusSource: String {
        coordinator.hasStoredKey
            ? AppUIStrings.settingsAIConnectionKeySavedTitle
            : AppUIStrings.settingsAIConnectionNoKeyTitle
    }

    private func providerTitleSource(_ id: AIProviderID) -> String {
        switch id {
        case .claude: return AppUIStrings.settingsAIProviderClaudeTitle
        case .chatGPTOpenAI: return AppUIStrings.settingsAIProviderChatGPTOpenAITitle
        case .gemini: return AppUIStrings.settingsAIProviderGeminiTitle
        case .muse: return AppUIStrings.settingsAIProviderMuseTitle
        case .pickle: return AppUIStrings.settingsAIProviderPickleTitle
        case .appleFoundationModels: return AppUIStrings.settingsAIProviderAppleFoundationModelsTitle
        case .downloadedLocalLLM: return AppUIStrings.settingsAIProviderDownloadedLocalLLMTitle
        case .futureApproved: return AppUIStrings.settingsAIProviderFutureApprovedTitle
        }
    }

    private func text(_ source: String) -> String {
        appUILocalization.text(source)
    }

    private func detailText(_ source: String) -> some View {
        Text(text(source))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func statusLine(_ source: String, isError: Bool) -> some View {
        Text(text(source))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(
                isError
                    ? editorInterfaceSettings.palette.destructiveAccent
                    : editorInterfaceSettings.palette.secondaryText
            )
            .fixedSize(horizontal: false, vertical: true)
    }

    private func actionButton(
        title: String,
        identifier: String,
        isProminent: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: text(title),
            accessibilityID: identifier,
            isProminent: isProminent,
            action: action
        )
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }
}
