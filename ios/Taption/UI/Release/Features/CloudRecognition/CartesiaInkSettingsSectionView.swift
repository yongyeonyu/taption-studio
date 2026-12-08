import SwiftUI

/// Settings > AI > Providers: the opt-in cloud recognition engine
/// (FNR1207A01, beta). On-device recognition is the default; this section is
/// the only place the cloud engine can be chosen, and choosing it needs the
/// user's own key and an explicit confirmation that audio is sent to Cartesia.
/// The key is typed into a secure field and never shown back.
struct CartesiaInkSettingsSectionView: View {
    var selection = CartesiaInkSelectionStore()
    var credentials: any CartesiaInkCredentialStoring = CartesiaInkKeychainCredentialStore()

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var keyDraft = ""
    @State private var hasKey = false
    @State private var isSelected = false
    @State private var isConfirmingTransfer = false
    @State private var keyRejected = false

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(title: text(AppUIStrings.cartesiaSettingsSectionTitle))

            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    detailText(AppUIStrings.cartesiaSettingsSectionDetail)

                    HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.rowSpacing) {
                        Text(verbatim: "Cartesia Ink")
                            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                        Text(text(hasKey
                            ? AppUIStrings.cartesiaSettingsReadyTitle
                            : AppUIStrings.cartesiaSettingsKeyRequiredTitle))
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                            .foregroundStyle(hasKey
                                ? editorInterfaceSettings.palette.accentPrimary
                                : editorInterfaceSettings.palette.mutedText)
                            .accessibilityIdentifier("label.settings.cloud_recognition.status")
                    }
                    .accessibilityElement(children: .combine)

                    SecureField(text(AppUIStrings.cartesiaSettingsKeyFieldTitle), text: $keyDraft)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .settingsPopupValueChrome()
                        .accessibilityLabel(text(AppUIStrings.cartesiaSettingsKeyFieldTitle))
                        .accessibilityIdentifier("field.settings.cloud_recognition.key")
                        .onSubmit(saveKey)

                    detailText(AppUIStrings.cartesiaSettingsKeyStorageDetail)

                    HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        actionButton(
                            title: hasKey
                                ? AppUIStrings.settingsAIConnectionReplaceKeyTitle
                                : AppUIStrings.settingsAIConnectionSaveKeyTitle,
                            identifier: "button.settings.cloud_recognition.save_key",
                            isProminent: true,
                            isEnabled: CartesiaInkKeychainCredentialStore.normalized(keyDraft) != nil,
                            action: saveKey
                        )
                        if hasKey {
                            actionButton(
                                title: AppUIStrings.settingsAIConnectionDeleteKeyTitle,
                                identifier: "button.settings.cloud_recognition.delete_key",
                                isProminent: false,
                                isEnabled: true,
                                action: deleteKey
                            )
                        }
                        Spacer(minLength: 0)
                    }

                    if keyRejected {
                        detailText(AppUIStrings.cartesiaSettingsKeyRejected)
                    }
                }
            }

            SettingsPopupCard {
                HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                        Text(text(AppUIStrings.cartesiaSettingsUseTitle))
                            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        detailText(AppUIStrings.cartesiaSettingsUseDetail)
                    }
                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                    SettingsPopupToggleControl(
                        title: text(AppUIStrings.cartesiaSettingsUseTitle),
                        detail: text(AppUIStrings.cartesiaSettingsUseDetail),
                        isOn: isSelected,
                        isEnabled: hasKey || isSelected,
                        accessibilityID: "toggle.settings.cloud_recognition.use",
                        action: toggleSelection
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.cloud_recognition")
        .onAppear(perform: refresh)
        .alert(
            text(AppUIStrings.cartesiaTransferConfirmTitle),
            isPresented: $isConfirmingTransfer
        ) {
            Button(text(AppUIStrings.cartesiaTransferConfirmButton)) {
                guard CartesiaInkRoutePolicy.canSelect(hasKey: hasKey, transferConfirmed: true) else { return }
                selection.isCloudEngineSelected = true
                refresh()
            }
            Button(text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {}
        } message: {
            Text(text(AppUIStrings.cartesiaTransferConfirmMessage))
        }
    }

    private func refresh() {
        hasKey = credentials.hasKey
        // A choice without a key cannot run: show it as off.
        isSelected = selection.isCloudEngineSelected && hasKey
    }

    private func saveKey() {
        do {
            try credentials.saveKey(keyDraft)
            keyDraft = ""
            keyRejected = false
        } catch {
            keyRejected = true
        }
        refresh()
    }

    private func deleteKey() {
        try? credentials.deleteKey()
        // Without a key the engine falls back to on-device; turn the choice off too.
        selection.isCloudEngineSelected = false
        keyRejected = false
        refresh()
    }

    private func toggleSelection() {
        if isSelected {
            selection.isCloudEngineSelected = false
            refresh()
        } else if hasKey {
            isConfirmingTransfer = true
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
