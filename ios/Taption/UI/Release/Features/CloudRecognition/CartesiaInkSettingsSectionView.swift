import SwiftUI

/// Settings > AI: the opt-in cloud recognition engine (FNR1207A01, beta;
/// moved out of the closed AI tab by ELB1212A01 so Release builds show it). On-device recognition is the default; this section is
/// the only place the cloud engine can be chosen, and choosing it needs the
/// user's own key and an explicit confirmation that audio is sent to Cartesia.
/// The key is typed into a secure field and never shown back.
struct CartesiaInkSettingsSectionView: View {
    /// ELB1209A01: one card set per provider; the section label shows once.
    var provider: CloudSTTProvider = .cartesiaInk
    var showsSectionLabel = true
    var selections: [CloudSTTProvider: CartesiaInkSelectionStore] = Dictionary(
        uniqueKeysWithValues: CloudSTTProvider.allCases.map { ($0, CartesiaInkSelectionStore(provider: $0)) }
    )
    var credentials: any CartesiaInkCredentialStoring = CartesiaInkKeychainCredentialStore()
    /// STTUNI1213 (owner 2026-12-13): the Auto Caption list offers a cloud
    /// engine only when its key is saved and the connection was checked. The
    /// check runs when a key is saved and from the button below; it sends the
    /// key to its own provider and nothing else.
    var connections = CloudSTTConnectionStore()
    var checkConnection: @Sendable (CloudSTTProvider, String) async -> CloudSTTConnectionCheckOutcome = {
        await CloudSTTConnectionCheck.run(provider: $0, apiKey: $1)
    }

    private var selection: CartesiaInkSelectionStore {
        selections[provider] ?? CartesiaInkSelectionStore(provider: provider)
    }

    private var copy: CloudSTTProviderCopy { provider.copy }

    private var identifierSuffix: String {
        provider == .cartesiaInk ? "" : ".\(provider.rawValue)"
    }

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    @State private var keyDraft = ""
    @State private var hasKey = false
    /// AITAB1213: mask and last four characters of the saved key; never the key.
    @State private var keyHint: String?
    @State private var isSelected = false
    @State private var isConfirmingTransfer = false
    @State private var keyRejected = false
    @State private var isConnected = false
    @State private var isCheckingConnection = false
    @State private var connectionFailure: String?
    @State private var connectionCheckGeneration = 0

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            if showsSectionLabel {
                SettingsPopupSectionLabel(title: text(AppUIStrings.cartesiaSettingsSectionTitle))
            }

            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                    if showsSectionLabel {
                        detailText(AppUIStrings.cloudRecognitionSettingsSectionDetail)
                    }

                    HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        Text(text(provider.settingsAPITitle))
                            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                        Text(text(hasKey
                            ? (isConnected
                                ? AppUIStrings.sttModelCloudConnectedStatus
                                : AppUIStrings.cartesiaSettingsReadyTitle)
                            : AppUIStrings.cartesiaSettingsKeyRequiredTitle))
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                            .foregroundStyle(hasKey
                                ? editorInterfaceSettings.palette.accentPrimary
                                : editorInterfaceSettings.palette.mutedText)
                            .accessibilityIdentifier("label.settings.cloud_recognition.status\(identifierSuffix)")
                        if let url = provider.keyManagementURL {
                            Link(destination: url) {
                                Image(systemName: "arrow.up.right.square")
                                    .frame(width: TaptionControlMetrics.minimumTouchTargetHeight,
                                           height: TaptionControlMetrics.minimumTouchTargetHeight)
                                    .contentShape(Rectangle())
                            }
                            .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                            .accessibilityLabel(text(provider.keyLinkLabel))
                            .accessibilityIdentifier("button.settings.cloud_recognition.open_keys\(identifierSuffix)")
                        }
                    }
                    .accessibilityElement(children: .contain)

                    SecureField(text(copy.settingsKeyFieldTitle), text: $keyDraft)
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                        .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
                        .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                        .settingsPopupValueChrome()
                        .accessibilityLabel(text(copy.settingsKeyFieldTitle))
                        .accessibilityIdentifier("field.settings.cloud_recognition.key\(identifierSuffix)")
                        .onSubmit(saveKey)

                    detailText(copy.settingsKeyStorageDetail)

                    if let keyHint {
                        Text(verbatim: keyHint)
                            .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .privacySensitive()
                            .accessibilityIdentifier("label.settings.cloud_recognition.key_hint\(identifierSuffix)")
                    }

                    HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        actionButton(
                            title: hasKey
                                ? AppUIStrings.settingsAIConnectionReplaceKeyTitle
                                : AppUIStrings.settingsAIConnectionSaveKeyTitle,
                            identifier: "button.settings.cloud_recognition.save_key\(identifierSuffix)",
                            isProminent: true,
                            isEnabled: CartesiaInkKeychainCredentialStore.normalized(keyDraft) != nil,
                            action: saveKey
                        )
                        if hasKey {
                            actionButton(
                                title: AppUIStrings.settingsAIConnectionDeleteKeyTitle,
                                identifier: "button.settings.cloud_recognition.delete_key\(identifierSuffix)",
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

                    if hasKey, !isConnected {
                        HStack(spacing: TaptionPopupMetrics.rowSpacing) {
                            if isCheckingConnection {
                                detailText(AppUIStrings.settingsAIConnectionCheckingMessage)
                            } else {
                                actionButton(
                                    title: AppUIStrings.settingsAIConnectionCheckTitle,
                                    identifier: "button.settings.cloud_recognition.check_connection\(identifierSuffix)",
                                    isProminent: false,
                                    isEnabled: true,
                                    action: startConnectionCheck
                                )
                            }
                            Spacer(minLength: 0)
                        }
                        if let connectionFailure, !isCheckingConnection {
                            detailText(connectionFailure)
                                .accessibilityIdentifier(
                                    "label.settings.cloud_recognition.connection_failure\(identifierSuffix)"
                                )
                        }
                    }
                }
            }

            SettingsPopupCard {
                HStack(alignment: .center, spacing: TaptionPopupMetrics.rowSpacing) {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                        Text(text(copy.settingsUseTitle))
                            .font(.system(size: TaptionTypographyMetrics.bodyFontSize, weight: .medium))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        detailText(copy.settingsUseDetail)
                    }
                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                    SettingsPopupToggleControl(
                        title: text(copy.settingsUseTitle),
                        detail: text(copy.settingsUseDetail),
                        isOn: isSelected,
                        isEnabled: hasKey || isSelected,
                        accessibilityID: "toggle.settings.cloud_recognition.use\(identifierSuffix)",
                        action: toggleSelection
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.cloud_recognition\(identifierSuffix)")
        .onAppear(perform: refresh)
        // Choosing the other provider turns this one off; show that at once.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            refresh()
        }
        .alert(
            text(copy.transferConfirmTitle),
            isPresented: $isConfirmingTransfer
        ) {
            Button(text(AppUIStrings.cartesiaTransferConfirmButton)) {
                guard CartesiaInkRoutePolicy.canSelect(hasKey: hasKey, transferConfirmed: true) else { return }
                CloudSTTProviderSelection.select(provider, stores: selections)
                refresh()
            }
            Button(text(AppUIStrings.subtitleStyleCancelTitle), role: .cancel) {}
        } message: {
            Text(text(copy.transferConfirmMessage))
        }
    }

    private func refresh() {
        hasKey = credentials.hasKey
        keyHint = hasKey ? AISettingsKeyMask.hint(for: credentials.readKey()) : nil
        isConnected = hasKey && connections.isVerified(provider)
        // A choice without a key cannot run: show it as off.
        isSelected = selection.isCloudEngineSelected && hasKey
    }

    private func saveKey() {
        do {
            try credentials.saveKey(keyDraft)
            keyDraft = ""
            keyRejected = false
            // A new key has not been accepted by the provider yet.
            connections.setVerified(false, provider: provider)
            refresh()
            startConnectionCheck()
            return
        } catch {
            keyRejected = true
        }
        refresh()
    }

    private func startConnectionCheck() {
        guard let key = credentials.readKey() else { return }
        connectionCheckGeneration += 1
        let generation = connectionCheckGeneration
        let provider = provider
        let check = checkConnection
        isCheckingConnection = true
        connectionFailure = nil
        Task { @MainActor in
            let outcome = await check(provider, key)
            // A key replaced or deleted meanwhile owns its own check.
            guard generation == connectionCheckGeneration else { return }
            isCheckingConnection = false
            switch outcome {
            case .connected:
                connections.setVerified(true, provider: provider)
            case .keyRejected:
                connections.setVerified(false, provider: provider)
                connectionFailure = AppUIStrings.cloudRecognitionConnectionKeyRejected
            case .unreachable:
                connectionFailure = AppUIStrings.cloudRecognitionConnectionUnreachable
            }
            AutomationLogger.shared.log("cloud_stt_connection_check", fields: [
                "provider": .string(provider.rawValue),
                "status": .string(outcome.logToken)
            ])
            refresh()
        }
    }

    private func deleteKey() {
        try? credentials.deleteKey()
        connectionCheckGeneration += 1
        isCheckingConnection = false
        connectionFailure = nil
        connections.setVerified(false, provider: provider)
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

extension CloudSTTProvider {
    var settingsAPITitle: String {
        switch self {
        case .cartesiaInk: return AppUIStrings.settingsCartesiaInkAPI
        case .elevenLabsScribe: return AppUIStrings.settingsElevenLabsScribeAPI
        }
    }

    var keyManagementURL: URL? {
        switch self {
        case .cartesiaInk: return URL(string: "https://play.cartesia.ai/keys")
        case .elevenLabsScribe: return URL(string: "https://elevenlabs.io/app/developers/api-keys")
        }
    }

    var keyLinkLabel: String {
        switch self {
        case .cartesiaInk: return AppUIStrings.settingsCartesiaIssueKey
        case .elevenLabsScribe: return AppUIStrings.settingsElevenIssueKey
        }
    }
}
