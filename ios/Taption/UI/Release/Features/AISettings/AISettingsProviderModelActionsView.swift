import SwiftUI

struct AISettingsProviderModelActionsView: View {
    let presentation: AISettingsLocalModelPresentation
    let localization: AppUILocalization
    let onSelectModel: (String) -> Void
    let onInstall: () -> Void
    let onCancel: () -> Void
    let onDelete: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
            Rectangle()
                .fill(editorInterfaceSettings.palette.divider)
                .frame(height: 1)
                .accessibilityHidden(true)

            Text(localization.text(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelSectionTitle))
                .font(.system(
                    size: TaptionTypographyMetrics.bodyFontSize,
                    weight: .medium
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            if presentation.models.isEmpty {
                Text(localization.text(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelNoModelTitle))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            } else {
                modelPicker
            }

            lifecycleRow
        }
        .accessibilityIdentifier("group.settings.ai.local_llm_model")
    }

    private var modelPicker: some View {
        TaptionPopupMenu(
            title: localization.text(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelChooseTitle),
            systemImage: "cpu"
        ) {
            ForEach(presentation.models) { model in
                Button {
                    onSelectModel(model.id)
                } label: {
                    HStack {
                        Text(model.title)
                        if model.id == presentation.selectedModelID {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(presentation.selectedModel?.title
                        ?? localization.text(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelChooseTitle))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                    if let detail = presentation.selectedModel?.detail {
                        Text(detail)
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    }
                    if let sizeBytes = presentation.selectedModel?.sizeBytes {
                        Text(ByteCountFormatter.string(
                            fromByteCount: sizeBytes,
                            countStyle: .file
                        ))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
            }
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .settingsPopupValueChrome()
        }
        .accessibilityLabel(localization.text(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelChooseTitle))
        .accessibilityIdentifier("menu.settings.ai.local_llm_model")
    }

    @ViewBuilder
    private var lifecycleRow: some View {
        switch presentation.installState {
        case .notAdmitted:
            statusText(AppUIStrings.settingsAIAvailabilityNotAdmittedTitle)
        case .notInstalled:
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                statusText(AppUIStrings.settingsAIAvailabilityModelRequiredTitle)
                Spacer(minLength: 0)
                actionButton(
                    title: AppUIStrings.settingsAIProviderDownloadedLocalLLMModelInstallTitle,
                    identifier: "button.settings.ai.local_llm.install",
                    isProminent: true,
                    isEnabled: presentation.canInstall,
                    action: onInstall
                )
            }
        case .downloading(let progress):
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                ProgressView(value: progress)
                    .frame(maxWidth: 120)
                statusText(AppUIStrings.settingsAIAvailabilityDownloadInProgressTitle)
                Spacer(minLength: 0)
                actionButton(
                    title: AppUIStrings.settingsAIProviderDownloadedLocalLLMModelCancelTitle,
                    identifier: "button.settings.ai.local_llm.cancel",
                    isProminent: false,
                    isEnabled: presentation.canCancel,
                    action: onCancel
                )
            }
        case .installed:
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                Text(localization.text(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelInstalledTitle))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                Spacer(minLength: 0)
                actionButton(
                    title: AppUIStrings.settingsAIProviderDownloadedLocalLLMModelDeleteTitle,
                    identifier: "button.settings.ai.local_llm.delete",
                    isProminent: false,
                    isEnabled: presentation.canDelete,
                    action: onDelete
                )
            }
        case .failed:
            HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                Text(presentation.errorMessage
                    ?? localization.text(AppUIStrings.settingsAIAvailabilityErrorTitle))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                Spacer(minLength: 0)
                actionButton(
                    title: AppUIStrings.settingsAIProviderDownloadedLocalLLMModelRetryTitle,
                    identifier: "button.settings.ai.local_llm.retry",
                    isProminent: false,
                    isEnabled: presentation.canInstall,
                    action: onInstall
                )
            }
        }
    }

    private func statusText(_ source: String) -> some View {
        Text(localization.text(source))
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
    }

    private func actionButton(
        title: String,
        identifier: String,
        isProminent: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: localization.text(title),
            accessibilityID: identifier,
            isProminent: isProminent,
            action: action
        )
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
    }
}
