import SwiftUI

extension EditorSettingsPopupView {
    var aiCategoryContent: some View {
        AISettingsCategoryView()
    }
}

private struct AISettingsCategoryView: View {
    @StateObject private var coordinator = AISettingsCoordinator()
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            VStack(alignment: .leading, spacing: 5) {
                SettingsPopupSectionLabel(
                    title: appUILocalization.text(
                        AppUIStrings.settingsAIAvailabilitySectionTitle
                    )
                )
                Text(
                    appUILocalization.text(
                        AppUIStrings.settingsAIAvailabilitySectionDetail
                    )
                )
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, EditorSettingsPopupView.Metrics.panelPadding)

            SettingsPopupSectionLabel(
                title: appUILocalization.text(
                    AppUIStrings.settingsAIProvidersSectionTitle
                )
            )
            .padding(.horizontal, EditorSettingsPopupView.Metrics.panelPadding)

            ForEach(coordinator.state.providerRows) { row in
                AISettingsProviderRowView(
                    row: row,
                    localization: appUILocalization
                )
            }
        }
        .padding(.bottom, EditorSettingsPopupView.Metrics.panelPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai")
    }
}

private struct AISettingsProviderRowView: View {
    let row: AISettingsProviderRow
    let localization: AppUILocalization

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(localization.text(providerTitleSource))
                        .font(.system(
                            size: TaptionTypographyMetrics.panelTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    Spacer(minLength: 8)

                    availabilityBadge(row.availability)
                }

                Text(localization.text(providerDetailSource))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                Rectangle()
                    .fill(editorInterfaceSettings.palette.divider)
                    .frame(height: 1)
                    .accessibilityHidden(true)

                ForEach(AIProviderCapability.allCases, id: \.self) { capability in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(localization.text(capabilityTitleSource(capability)))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .medium
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                        Spacer(minLength: 8)

                        availabilityBadge(row.availability(for: capability), compact: true)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(
                        "row.settings.ai.provider.\(row.id.rawValue).capability.\(capability.rawValue)"
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.settings.ai.provider.\(row.id.rawValue)")
    }

    private var providerTitleSource: String {
        switch row.id {
        case .appleFoundationModels:
            return AppUIStrings.settingsAIProviderAppleFoundationModelsTitle
        case .downloadedLocalLLM:
            return AppUIStrings.settingsAIProviderDownloadedLocalLLMTitle
        case .chatGPTOpenAI:
            return AppUIStrings.settingsAIProviderChatGPTOpenAITitle
        case .gemini:
            return AppUIStrings.settingsAIProviderGeminiTitle
        case .futureApproved:
            return AppUIStrings.settingsAIProviderFutureApprovedTitle
        }
    }

    private var providerDetailSource: String {
        switch row.id {
        case .appleFoundationModels:
            return AppUIStrings.settingsAIProviderAppleFoundationModelsDetail
        case .downloadedLocalLLM:
            return AppUIStrings.settingsAIProviderDownloadedLocalLLMDetail
        case .chatGPTOpenAI:
            return AppUIStrings.settingsAIProviderChatGPTOpenAIDetail
        case .gemini:
            return AppUIStrings.settingsAIProviderGeminiDetail
        case .futureApproved:
            return AppUIStrings.settingsAIProviderFutureApprovedDetail
        }
    }

    private func capabilityTitleSource(_ capability: AIProviderCapability) -> String {
        switch capability {
        case .translation:
            return AppUIStrings.settingsAICapabilityTranslationTitle
        case .proofreading:
            return AppUIStrings.settingsAICapabilityProofreadingTitle
        case .training:
            return AppUIStrings.settingsAICapabilityTrainingTitle
        }
    }

    private func availabilityBadge(
        _ availability: AIProviderAvailability,
        compact: Bool = false
    ) -> some View {
        Text(localization.text(availabilityTitleSource(availability)))
            .font(.system(
                size: TaptionTypographyMetrics.metadataFontSize,
                weight: .semibold
            ))
            .foregroundStyle(availabilityForeground(availability))
            .padding(.horizontal, compact ? 6 : 8)
            .frame(minHeight: compact ? 22 : 24)
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
            )
            .overlay(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.microCornerRadius,
                    style: .continuous
                )
                .stroke(
                    availabilityForeground(availability).opacity(0.55),
                    lineWidth: 1
                )
            )
            .accessibilityValue(localization.text(availabilityTitleSource(availability)))
    }

    private func availabilityTitleSource(_ availability: AIProviderAvailability) -> String {
        switch availability {
        case .available:
            return AppUIStrings.settingsAIAvailabilityAvailableTitle
        case .unavailable:
            return AppUIStrings.settingsAIAvailabilityUnavailableTitle
        case .notAdmitted:
            return AppUIStrings.settingsAIAvailabilityNotAdmittedTitle
        case .modelRequired:
            return AppUIStrings.settingsAIAvailabilityModelRequiredTitle
        case .downloadInProgress:
            return AppUIStrings.settingsAIAvailabilityDownloadInProgressTitle
        case .connected:
            return AppUIStrings.settingsAIAvailabilityConnectedTitle
        case .consentRequired:
            return AppUIStrings.settingsAIAvailabilityConsentRequiredTitle
        case .error:
            return AppUIStrings.settingsAIAvailabilityErrorTitle
        }
    }

    private func availabilityForeground(_ availability: AIProviderAvailability) -> Color {
        switch availability {
        case .available, .connected:
            return editorInterfaceSettings.palette.accentPrimary
        case .error:
            return editorInterfaceSettings.palette.destructiveAccent
        default:
            return editorInterfaceSettings.palette.mutedText
        }
    }
}
