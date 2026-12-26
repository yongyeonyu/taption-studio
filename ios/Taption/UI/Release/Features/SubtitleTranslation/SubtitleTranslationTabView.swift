import SwiftUI

struct SubtitleTranslationTabView: View {
    let state: SubtitleTranslationProjectState
    let presentation: AutoCaptionTranslationPresentation
    let languageCandidates: [SubtitleTranslationLanguageCandidate]
    let searchText: String
    let sourceLanguageTag: String
    let hasSourceSubtitles: Bool
    let onSetEnabled: (Bool) -> Void
    let onSetOutputStyle: (SubtitleTranslationOutputStyle) -> Void
    let onUpdateSearch: (String) -> Void
    let onRefreshLanguages: () -> Void
    let onAddTarget: (String) -> Void
    let onRemoveTarget: (String) -> Void
    let onSelectTrack: (UUID?) -> Void
    let onStart: () -> Void
    let onCancel: () -> Void
    let onExport: () -> Void
    let providerPresentation: SubtitleTranslationProviderPresentation
    let onSelectProvider: (SubtitleTranslationPresentationProvider) -> Void
    let onSelectLocalModel: (String) -> Void
    let onInstallLocalModel: () -> Void
    let onCancelLocalModelDownload: () -> Void
    let onDeleteLocalModel: () -> Void
    let onPrepareExternalAIRequest: () -> Void
    let onCopyExternalAIRequest: () -> Void
    let onImportExternalAIResult: () -> Void
    let onApplyExternalAIProposal: () -> Void
    let onClearExternalAIExchange: () -> Void

    init(
        state: SubtitleTranslationProjectState,
        presentation: AutoCaptionTranslationPresentation,
        languageCandidates: [SubtitleTranslationLanguageCandidate],
        searchText: String,
        sourceLanguageTag: String,
        hasSourceSubtitles: Bool,
        onSetEnabled: @escaping (Bool) -> Void,
        onSetOutputStyle: @escaping (SubtitleTranslationOutputStyle) -> Void,
        onUpdateSearch: @escaping (String) -> Void,
        onRefreshLanguages: @escaping () -> Void,
        onAddTarget: @escaping (String) -> Void,
        onRemoveTarget: @escaping (String) -> Void,
        onSelectTrack: @escaping (UUID?) -> Void,
        onStart: @escaping () -> Void,
        onCancel: @escaping () -> Void,
        onExport: @escaping () -> Void,
        providerPresentation: SubtitleTranslationProviderPresentation = .initial,
        onSelectProvider: @escaping (SubtitleTranslationPresentationProvider) -> Void = { _ in },
        onSelectLocalModel: @escaping (String) -> Void = { _ in },
        onInstallLocalModel: @escaping () -> Void = {},
        onCancelLocalModelDownload: @escaping () -> Void = {},
        onDeleteLocalModel: @escaping () -> Void = {},
        onPrepareExternalAIRequest: @escaping () -> Void = {},
        onCopyExternalAIRequest: @escaping () -> Void = {},
        onImportExternalAIResult: @escaping () -> Void = {},
        onApplyExternalAIProposal: @escaping () -> Void = {},
        onClearExternalAIExchange: @escaping () -> Void = {}
    ) {
        self.state = state
        self.presentation = presentation
        self.languageCandidates = languageCandidates
        self.searchText = searchText
        self.sourceLanguageTag = sourceLanguageTag
        self.hasSourceSubtitles = hasSourceSubtitles
        self.onSetEnabled = onSetEnabled
        self.onSetOutputStyle = onSetOutputStyle
        self.onUpdateSearch = onUpdateSearch
        self.onRefreshLanguages = onRefreshLanguages
        self.onAddTarget = onAddTarget
        self.onRemoveTarget = onRemoveTarget
        self.onSelectTrack = onSelectTrack
        self.onStart = onStart
        self.onCancel = onCancel
        self.onExport = onExport
        self.providerPresentation = providerPresentation
        self.onSelectProvider = onSelectProvider
        self.onSelectLocalModel = onSelectLocalModel
        self.onInstallLocalModel = onInstallLocalModel
        self.onCancelLocalModelDownload = onCancelLocalModelDownload
        self.onDeleteLocalModel = onDeleteLocalModel
        self.onPrepareExternalAIRequest = onPrepareExternalAIRequest
        self.onCopyExternalAIRequest = onCopyExternalAIRequest
        self.onImportExternalAIResult = onImportExternalAIResult
        self.onApplyExternalAIProposal = onApplyExternalAIProposal
        self.onClearExternalAIExchange = onClearExternalAIExchange
    }

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.batchCaptionQueueMode) private var isBatchCaptionQueueMode
    @Environment(\.batchCaptionQueueDocumentLocked) private var isDocumentEditingBlocked
    @State private var externalAITranslationReview = ExternalAITranslationReviewSession()

    private var canStart: Bool {
        !isBatchCaptionQueueMode && !isDocumentEditingBlocked
            && state.isEnabled
            && hasSourceSubtitles
            && !state.targetLanguageTags.isEmpty
            && !presentation.isRunning
            && providerPresentation.selectedProvider != .chatGPTManual
    }

    private var completedCurrentTracks: [SubtitleTranslationTrack] {
        state.tracks.filter {
            !$0.isStale
                && $0.outputStyle == state.outputStyle
                && $0.providerID == state.providerID
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SettingsPopupCard {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(uiText(AppUIStrings.autoTranslationTitle))
                            .font(.system(
                                size: TaptionTypographyMetrics.panelTitleFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        Text(uiText(AppUIStrings.autoTranslationDetail))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    SettingsPopupToggleControl(
                        title: uiText(AppUIStrings.autoTranslationTitle),
                        detail: uiText(AppUIStrings.autoTranslationDetail),
                        isOn: state.isEnabled,
                        isEnabled: !presentation.isRunning,
                        accessibilityID: "toggle.auto_caption_menu.translation",
                        action: { onSetEnabled(!state.isEnabled) }
                    )
                }
            }

            Group {
                outputStyleCard
                providerCard
                sourceLanguageCard
                targetLanguagesCard
                if !completedCurrentTracks.isEmpty {
                    previewTrackCard
                }
                // DEBUG-only `FEAT-028` Phase 3, under the same gate as the AI
                // tab's Providers preview; Release never shows it.
                if EditorSettingsPopupView.showsExternalAIConnectionPreview,
                   state.activeTrack != nil {
                    ExternalAITranslationReviewSectionView(
                        session: externalAITranslationReview, state: state
                    )
                }
                progressCard
                actionRow
            }
            .disabled(!state.isEnabled)
            .taptionDisabledAppearance(!state.isEnabled)
        }
        .onAppear(perform: onRefreshLanguages)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.auto_caption_menu.translation")
    }

    private var outputStyleCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 8) {
                SettingsPopupSectionLabel(
                    title: uiText(AppUIStrings.autoTranslationOutputStyleTitle)
                )
                SettingsPopupSegmentedControl(
                    selection: Binding(
                        get: { state.outputStyle },
                        set: onSetOutputStyle
                    ),
                    options: [
                        SettingsSegmentedOption(
                            value: .translatedOnly,
                            title: uiText(
                                AppUIStrings.autoTranslationTranslatedOnlyTitle
                            ),
                            id: "translated_only"
                        ),
                        SettingsSegmentedOption(
                            value: .translationAndOriginal,
                            title: uiText(
                                AppUIStrings.autoTranslationWithOriginalTitle
                            ),
                            id: "translation_and_original"
                        )
                    ],
                    accessibilityID: "segmented.auto_caption_menu.translation.output"
                )
                Text(uiText(AppUIStrings.autoTranslationUnlimitedTargetsDetail))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
        }
    }

    private var providerCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 8) {
                providerRow(
                    title: uiText(AppUIStrings.autoTranslationAppleProviderTitle),
                    detail: uiText(AppUIStrings.autoTranslationAppleProviderDetail),
                    provider: .apple,
                    isSelected: providerPresentation.selectedProvider == .apple,
                    isEnabled: true,
                    identifier: "button.auto_caption_menu.translation.provider.apple"
                )
                Divider().overlay(editorInterfaceSettings.palette.cardBorder)
                providerRow(
                    title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMTitle),
                    detail: uiText(AppUIStrings.autoTranslationLocalLLMProviderDetail),
                    provider: .downloadedLocalLLM,
                    isSelected: providerPresentation.selectedProvider == .downloadedLocalLLM,
                    isEnabled: providerPresentation.localModel.installState != .notAdmitted,
                    identifier: "button.auto_caption_menu.translation.provider.local_llm"
                )
                if providerPresentation.selectedProvider == .downloadedLocalLLM {
                    localModelCard
                }
                Divider().overlay(editorInterfaceSettings.palette.cardBorder)
                providerRow(
                    title: uiText(AppUIStrings.autoTranslationManualChatGPTTitle),
                    detail: uiText(AppUIStrings.autoTranslationManualChatGPTProviderDetail),
                    provider: .chatGPTManual,
                    isSelected: providerPresentation.selectedProvider == .chatGPTManual,
                    isEnabled: providerPresentation.externalExchange.isAvailable,
                    identifier: "button.auto_caption_menu.translation.provider.chatgpt_manual"
                )
                if providerPresentation.selectedProvider == .chatGPTManual {
                    manualExternalExchangeCard
                }
            }
        }
    }

    private func providerRow(
        title: String,
        detail: String,
        provider: SubtitleTranslationPresentationProvider,
        isSelected: Bool,
        isEnabled: Bool,
        identifier: String
    ) -> some View {
        Button {
            guard isEnabled else { return }
            onSelectProvider(provider)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(
                        isSelected
                            ? editorInterfaceSettings.palette.accentPrimary
                            : editorInterfaceSettings.palette.mutedText
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                    Text(detail)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .taptionDisabledAppearance(!isEnabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private var localModelCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 8) {
                SettingsPopupSectionLabel(title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelSectionTitle))

                if providerPresentation.localModel.models.isEmpty {
                    Text(uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelNoModelTitle))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                } else {
                    TaptionPopupMenu(
                        title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelChooseTitle),
                        systemImage: "cpu"
                    ) {
                        ForEach(providerPresentation.localModel.models) { model in
                            Button {
                                onSelectLocalModel(model.id)
                            } label: {
                                HStack {
                                    Text(model.title)
                                    if model.id == providerPresentation.localModel.selectedModelID {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(providerPresentation.localModel.selectedModel?.title
                                    ?? uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelChooseTitle))
                                    .font(.system(
                                        size: TaptionTypographyMetrics.metadataFontSize,
                                        weight: .semibold
                                    ))
                                if let detail = providerPresentation.localModel.selectedModel?.detail {
                                    Text(detail)
                                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.up.chevron.down")
                        }
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(.horizontal, 9)
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .settingsPopupValueChrome()
                    }
                    .accessibilityLabel(uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelChooseTitle))
                    .accessibilityIdentifier("menu.auto_caption_menu.translation.local_llm_model")
                }

                localModelInstallStatus
            }
        }
    }

    @ViewBuilder
    private var localModelInstallStatus: some View {
        let model = providerPresentation.localModel
        switch model.installState {
        case .notAdmitted:
            Text(uiText(AppUIStrings.settingsAIAvailabilityNotAdmittedTitle))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
        case .notInstalled:
            HStack(spacing: 8) {
                Text(uiText(AppUIStrings.settingsAIAvailabilityModelRequiredTitle))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelInstallTitle),
                    accessibilityID: "button.auto_caption_menu.translation.local_llm.install",
                    isProminent: true,
                    action: onInstallLocalModel
                )
                .disabled(!model.canInstall)
                .taptionDisabledAppearance(!model.canInstall)
            }
        case .downloading(let progress):
            HStack(spacing: 8) {
                ProgressView(value: progress)
                Text(uiText(AppUIStrings.settingsAIAvailabilityDownloadInProgressTitle))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelCancelTitle),
                    accessibilityID: "button.auto_caption_menu.translation.local_llm.cancel",
                    isProminent: false,
                    action: onCancelLocalModelDownload
                )
                .disabled(!model.canCancel)
            }
        case .installed:
            HStack(spacing: 8) {
                Text(uiText(AppUIStrings.settingsAIAvailabilityAvailableTitle))
                    .foregroundStyle(editorInterfaceSettings.palette.accentPrimary)
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelDeleteTitle),
                    accessibilityID: "button.auto_caption_menu.translation.local_llm.delete",
                    isProminent: false,
                    action: onDeleteLocalModel
                )
                .disabled(!model.canDelete)
            }
        case .failed:
            HStack(spacing: 8) {
                Text(model.errorMessage ?? uiText(AppUIStrings.settingsAIAvailabilityErrorTitle))
                    .foregroundStyle(editorInterfaceSettings.palette.destructiveAccent)
                Spacer(minLength: 0)
                SettingsPopupFooterActionButton(
                    title: uiText(AppUIStrings.settingsAIProviderDownloadedLocalLLMModelRetryTitle),
                    accessibilityID: "button.auto_caption_menu.translation.local_llm.retry",
                    isProminent: false,
                    action: onInstallLocalModel
                )
                .disabled(!model.canInstall)
            }
        }
    }

    private var manualExternalExchangeCard: some View {
        let exchange = providerPresentation.externalExchange
        return SettingsPopupCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(uiText(AppUIStrings.autoTranslationManualChatGPTDetail))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if let requestID = exchange.requestID {
                    Text(appUILocalization.text(
                        AppUIStrings.autoTranslationManualRequestIDTemplate,
                        replacements: ["{value1}": requestID]
                    ))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        design: .monospaced
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                }

                exchangeStatus(exchange)

                HStack(spacing: 8) {
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.autoTranslationManualPrepareTitle),
                        accessibilityID: "button.auto_caption_menu.translation.chatgpt.prepare",
                        isProminent: true,
                        action: onPrepareExternalAIRequest
                    )
                    .disabled(!exchange.canPrepareRequest)
                    .taptionDisabledAppearance(!exchange.canPrepareRequest)
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.autoTranslationManualCopyTitle),
                        accessibilityID: "button.auto_caption_menu.translation.chatgpt.copy",
                        isProminent: false,
                        action: onCopyExternalAIRequest
                    )
                    .disabled(!exchange.canCopyRequest)
                    .taptionDisabledAppearance(!exchange.canCopyRequest)
                }

                HStack(spacing: 8) {
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.autoTranslationManualImportTitle),
                        accessibilityID: "button.auto_caption_menu.translation.chatgpt.import",
                        isProminent: false,
                        action: onImportExternalAIResult
                    )
                    .disabled(!exchange.canImportResult)
                    .taptionDisabledAppearance(!exchange.canImportResult)
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.autoTranslationManualApplyTitle),
                        accessibilityID: "button.auto_caption_menu.translation.chatgpt.apply",
                        isProminent: true,
                        action: onApplyExternalAIProposal
                    )
                    .disabled(!exchange.canApplyProposal)
                    .taptionDisabledAppearance(!exchange.canApplyProposal)
                    SettingsPopupFooterActionButton(
                        title: uiText(AppUIStrings.autoTranslationManualClearTitle),
                        accessibilityID: "button.auto_caption_menu.translation.chatgpt.clear",
                        isProminent: false,
                        action: onClearExternalAIExchange
                    )
                }
            }
            .accessibilityIdentifier("group.auto_caption_menu.translation.chatgpt_exchange")
        }
    }

    @ViewBuilder
    private func exchangeStatus(
        _ exchange: SubtitleTranslationExternalAIExchangePresentation
    ) -> some View {
        if let errorMessage = exchange.errorMessage {
            Text(errorMessage)
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                .accessibilityIdentifier("status.auto_caption_menu.translation.chatgpt.error")
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(externalPhaseTitle(exchange.phase))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                if let translated = exchange.translatedCueCount,
                   let total = exchange.totalCueCount {
                    Text(appUILocalization.text(
                        AppUIStrings.autoTranslationManualCueCountTemplate,
                        replacements: [
                            "{value1}": "\(translated)",
                            "{value2}": "\(total)"
                        ]
                    ))
                    .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("status.auto_caption_menu.translation.chatgpt_exchange")
        }
    }

    private func externalPhaseTitle(
        _ phase: SubtitleTranslationExternalAIPhase
    ) -> String {
        switch phase {
        case .idle:
            return uiText(AppUIStrings.autoTranslationManualIdleTitle)
        case .requestPrepared:
            return uiText(AppUIStrings.autoTranslationManualRequestPreparedTitle)
        case .requestCopied:
            return uiText(AppUIStrings.autoTranslationManualRequestCopiedTitle)
        case .resultImported:
            return uiText(AppUIStrings.autoTranslationManualResultImportedTitle)
        case .proposalReady:
            return uiText(AppUIStrings.autoTranslationManualProposalReadyTitle)
        case .failed:
            return uiText(AppUIStrings.settingsAIAvailabilityErrorTitle)
        }
    }

    private var sourceLanguageCard: some View {
        SettingsPopupCard {
            HStack(spacing: 8) {
                SettingsPopupSectionLabel(
                    title: uiText(AppUIStrings.autoTranslationSourceLanguageTitle)
                )
                Spacer(minLength: 8)
                Text(localizedLanguageName(sourceLanguageTag))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .semibold
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                    .padding(.horizontal, 8)
                    .settingsPopupValueChrome()
                    .accessibilityIdentifier(
                        "value.auto_caption_menu.translation.source_language"
                    )
            }
        }
    }

    private var targetLanguagesCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 8) {
                SettingsPopupSectionLabel(
                    title: uiText(AppUIStrings.autoTranslationTargetLanguagesTitle)
                )
                selectedTargetRows
                TextField(
                    "",
                    text: Binding(
                        get: { searchText },
                        set: onUpdateSearch
                    ),
                    prompt: Text(uiText(AppUIStrings.autoTranslationSearchPlaceholder))
                        .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                )
                .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                .tint(editorInterfaceSettings.palette.accentPrimary)
                .textFieldStyle(.plain)
                .padding(.horizontal, 9)
                .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                .settingsPopupValueChrome()
                .accessibilityLabel(uiText(AppUIStrings.autoTranslationSearchPlaceholder))
                .accessibilityIdentifier(
                    "field.auto_caption_menu.translation.language_search"
                )

                LazyVStack(spacing: 4) {
                    ForEach(languageCandidates) { candidate in
                        languageCandidateRow(candidate)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var selectedTargetRows: some View {
        if state.targetLanguageTags.isEmpty {
            Text(uiText(AppUIStrings.autoTranslationNoTargetDetail))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
        } else {
            ForEach(state.targetLanguageTags, id: \.self) { tag in
                HStack(spacing: 8) {
                    Text(localizedLanguageName(tag))
                        .font(.system(
                            size: TaptionTypographyMetrics.metadataFontSize,
                            weight: .semibold
                        ))
                    Spacer(minLength: 8)
                    Button {
                        onRemoveTarget(tag)
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .frame(
                                width: TaptionControlMetrics.minimumTouchTargetHeight,
                                height: TaptionControlMetrics.minimumTouchTargetHeight
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        uiText(AppUIStrings.autoTranslationRemoveLanguageTitle)
                    )
                    .accessibilityIdentifier(
                        "button.auto_caption_menu.translation.remove.\(tag)"
                    )
                }
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }
        }
    }

    private func languageCandidateRow(
        _ candidate: SubtitleTranslationLanguageCandidate
    ) -> some View {
        let selected = state.targetLanguageTags.contains {
            $0.caseInsensitiveCompare(candidate.languageTag) == .orderedSame
        }
        let isSupported = candidate.availability != .unsupported
        let canAdd = isSupported
        return Button {
            guard isSupported, canAdd else { return }
            if selected {
                onRemoveTarget(candidate.languageTag)
            } else {
                onAddTarget(candidate.languageTag)
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                Text(candidate.displayName)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(availabilityTitle(candidate.availability))
                    .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
            }
            .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isSupported || !canAdd)
        .taptionDisabledAppearance(!(isSupported && canAdd))
        .accessibilityIdentifier(
            "button.auto_caption_menu.translation.language.\(candidate.languageTag)"
        )
    }

    private var previewTrackCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: 6) {
                SettingsPopupSectionLabel(
                    title: uiText(AppUIStrings.autoTranslationPreviewTitle)
                )
                ForEach(completedCurrentTracks) { track in
                    Button {
                        onSelectTrack(track.id)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: state.activeTrackID == track.id
                                ? "checkmark.circle.fill"
                                : "circle")
                            Text(localizedLanguageName(track.targetLanguageTag))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(
                        state.activeTrackID == track.id ? .isSelected : []
                    )
                    .accessibilityIdentifier(
                        "button.auto_caption_menu.translation.preview.\(track.targetLanguageTag)"
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var progressCard: some View {
        if presentation.phase != .idle || !presentation.targetProgress.isEmpty {
            SettingsPopupCard {
                VStack(alignment: .leading, spacing: 6) {
                    if let failure = presentation.targetProgress
                        .compactMap(\.failure).first {
                        Text(failureTitle(failure))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                            .accessibilityIdentifier(
                                "status.auto_caption_menu.translation.failure_summary"
                            )
                    } else if presentation.phase == .cancelled {
                        Text(uiText(AppUIStrings.autoCaptionRunCancelledReason))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                            .accessibilityIdentifier(
                                "status.auto_caption_menu.translation.cancelled"
                            )
                    } else if case .failed(let failure) = presentation.phase {
                        Text(failureTitle(failure))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                weight: .semibold
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.accentWarning)
                            .accessibilityIdentifier(
                                "status.auto_caption_menu.translation.failure_summary"
                            )
                    }
                    ForEach(presentation.targetProgress) { progress in
                        HStack(spacing: 8) {
                            Text(localizedLanguageName(progress.languageTag))
                                .frame(maxWidth: .infinity, alignment: .leading)
                            ProgressView(value: progress.fraction)
                                .frame(width: 84)
                            Text(appUILocalization.text(
                                AppUIStrings.autoTranslationCaptionProgressTemplate,
                                replacements: [
                                    "{value1}": "\(progress.completedCaptionCount)",
                                    "{value2}": "\(progress.totalCaptionCount)"
                                ]
                            ))
                            .font(.system(
                                size: TaptionTypographyMetrics.metadataFontSize,
                                design: .monospaced
                            ))
                            if let failure = progress.failure {
                                Text(failureTitle(failure))
                                .font(.system(
                                    size: TaptionTypographyMetrics.metadataFontSize,
                                    weight: .semibold
                                ))
                                .foregroundStyle(
                                    failure == .cancelled
                                        ? editorInterfaceSettings.palette.secondaryText
                                        : editorInterfaceSettings.palette.accentWarning
                                )
                            }
                        }
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(
                            "progress.auto_caption_menu.translation.\(progress.languageTag)"
                        )
                    }
                    translationTiming
                }
            }
        }
    }

    @ViewBuilder
    private var translationTiming: some View {
        if let startedAt = presentation.startedAt {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let now = presentation.terminalAt
                    ?? ProcessInfo.processInfo.systemUptime
                let elapsed = max(0, now - startedAt)
                let elapsedValue = AutoCaptionMenuRunTimingPolicy
                    .formattedElapsedTime(elapsed)
                let remainingValue = translationRemainingValue(elapsed: elapsed)
                VStack(alignment: .leading, spacing: 3) {
                    Text(appUILocalization.text(
                        AppUIStrings.autoCaptionElapsedTimeTemplate,
                        replacements: ["{value1}": elapsedValue]
                    ))
                    Text(appUILocalization.text(
                        AppUIStrings.autoCaptionEstimatedTimeRemainingTemplate,
                        replacements: ["{value1}": remainingValue]
                    ))
                }
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.secondaryText)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(appUILocalization.text(
                    AppUIStrings.autoCaptionRunTimingAccessibilityTemplate,
                    replacements: [
                        "{value1}": elapsedValue,
                        "{value2}": remainingValue
                    ]
                ))
                .accessibilityIdentifier(
                    "status.auto_caption_menu.translation.timing"
                )
            }
        }
    }

    private func translationRemainingValue(elapsed: TimeInterval) -> String {
        guard presentation.isRunning else {
            return AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(0)
        }
        guard presentation.overallProgress > 0,
              presentation.overallProgress < 1 else {
            return uiText(AppUIStrings.autoCaptionCalculatingEstimatedTimeTitle)
        }
        let remaining = elapsed
            * (1 - presentation.overallProgress)
            / presentation.overallProgress
        return AutoCaptionMenuRunTimingPolicy.formattedElapsedTime(remaining)
    }

    private func failureTitle(_ failure: AutoCaptionTranslationError) -> String {
        switch failure {
        case .noSourceSubtitles:
            uiText(AppUIStrings.autoTranslationNoSourceFailure)
        case .invalidTargets:
            uiText(AppUIStrings.autoTranslationInvalidTargetsFailure)
        case .sourceTargetMatch:
            uiText(AppUIStrings.autoTranslationSourceTargetMatchFailure)
        case .providerUnavailable:
            uiText(AppUIStrings.autoTranslationProviderUnavailableFailure)
        case .cancelled:
            uiText(AppUIStrings.autoCaptionRunCancelledReason)
        case .incompleteResponses:
            uiText(AppUIStrings.autoTranslationIncompleteResponsesFailure)
        case .staleSource:
            uiText(AppUIStrings.autoTranslationStaleSourceFailure)
        case .providerFailure:
            uiText(AppUIStrings.autoTranslationProviderFailure)
        }
    }

    private var actionRow: some View {
        HStack(spacing: 8) {
            if presentation.isRunning {
                SettingsPopupFooterActionButton(
                    title: uiText(AppUIStrings.autoTranslationCancelTitle),
                    accessibilityID: "button.auto_caption_menu.translation.cancel",
                    isProminent: false,
                    action: onCancel
                )
            } else {
                SettingsPopupFooterActionButton(
                    title: uiText(AppUIStrings.autoTranslationStartTitle),
                    accessibilityID: "button.auto_caption_menu.translation.start",
                    isProminent: true,
                    action: { if canStart { onStart() } }
                )
                .disabled(!canStart)
                .taptionDisabledAppearance(!canStart)
            }
            Spacer(minLength: 0)
            SettingsPopupFooterActionButton(
                title: uiText(AppUIStrings.autoTranslationExportTitle),
                accessibilityID: "button.auto_caption_menu.translation.export",
                isProminent: false,
                action: onExport
            )
            .disabled(completedCurrentTracks.isEmpty || presentation.isRunning)
            .taptionDisabledAppearance(completedCurrentTracks.isEmpty || presentation.isRunning)
        }
    }

    private func availabilityTitle(
        _ availability: SubtitleTranslationLanguageAvailability
    ) -> String {
        switch availability {
        case .installed:
            uiText(AppUIStrings.autoTranslationInstalledTitle)
        case .downloadable:
            uiText(AppUIStrings.autoTranslationDownloadRequiredTitle)
        case .unsupported:
            uiText(AppUIStrings.autoTranslationUnsupportedTitle)
        }
    }

    private func localizedLanguageName(_ languageTag: String) -> String {
        languageCandidates.first {
            $0.languageTag.caseInsensitiveCompare(languageTag) == .orderedSame
        }?.displayName
            ?? Locale.current.localizedString(forIdentifier: languageTag)
            ?? languageTag
    }

    private func uiText(_ source: String) -> String {
        appUILocalization.text(source)
    }
}
