import SwiftUI

extension EditorSettingsPopupView {
    /// DEBUG-only reopening of the closed AI tab and its Providers tab so the
    /// `FEAT-028` connection section can be checked in a simulator build.
    /// Always `false` in Release; reopening it for users is an owner decision.
    static var showsExternalAIConnectionPreview: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-FinalierExternalAIConnectionPreview")
        #else
        false
        #endif
    }

    /// The AI tab's only content while the AI settings are closed.
    var aiComingSoonContent: some View {
        Text(appUILocalization.text(AppUIStrings.settingsAIComingSoonMessage))
            .font(.system(size: TaptionTypographyMetrics.bodyFontSize))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.72))
            .frame(maxWidth: .infinity, minHeight: 240)
            .accessibilityIdentifier("label.settings.ai.coming_soon")
    }

    var aiCategoryContent: some View {
        AISettingsCategoryView(
            captions: subtitleLearningCaptions,
            sourceRevision: subtitleLearningSourceRevision,
            sourceFPS: subtitleLearningSourceFPS,
            currentLanguageTag: subtitleLearningLanguageTag,
            correctionNoteModel: correctionNoteModel,
            onApplyWordCorrections: onApplyWordCorrections,
            onApplySubtitleLearningProposalBatch: onApplySubtitleLearningProposalBatch,
            onPrepareEnglishTranslation: onPrepareEnglishTranslation,
            onDraftChanged: { hasSubtitleLearningDraftChanges = $0 },
            localModelPresentation: subtitleLearningLocalModelPresentation,
            onSelectLocalModel: onSelectSubtitleLearningLocalModel,
            onInstallLocalModel: onInstallSubtitleLearningLocalModel,
            onCancelLocalModelDownload: onCancelSubtitleLearningLocalModelDownload,
            onDeleteLocalModel: onDeleteSubtitleLearningLocalModel,
            externalAIProjectURL: externalAIProjectURL
        )
    }
}

private struct AISettingsCategoryView: View {
    let captions: [SubtitleSegment]
    let sourceRevision: Int
    let sourceFPS: Double
    let currentLanguageTag: String?
    @ObservedObject var correctionNoteModel: WordCorrectionNoteEditorViewModel
    let onApplyWordCorrections: (String?, WordCorrectionNote?) -> Void
    let onApplySubtitleLearningProposalBatch: (SubtitleLearningReviewedProposalBatch) -> Bool
    let onPrepareEnglishTranslation: () -> Void
    let onDraftChanged: (Bool) -> Void
    let localModelPresentation: AISettingsLocalModelPresentation
    let onSelectLocalModel: (String) -> Void
    let onInstallLocalModel: () -> Void
    let onCancelLocalModelDownload: () -> Void
    let onDeleteLocalModel: () -> Void
    let externalAIProjectURL: URL?
    @StateObject private var coordinator = AISettingsCoordinator()
    @StateObject private var externalAIConnection: ExternalAIConnectionCoordinator
    @State private var externalAIPolish = ExternalAIPolishSession()
    @State private var externalAISpeakerReview = ExternalAISpeakerReviewSession()
    @State private var externalAIGlossary = ExternalAIGlossarySession()
    @State private var externalAISound = ExternalAISoundDescriptionSession()
    @State private var externalAIPublishing = ExternalAIPublishingSession()
    @State private var externalAIShorts = ExternalAIShortsSession()
    @State private var externalAIQuestion = ExternalAITranscriptQuestionSession()
    @State private var externalAIEmphasis = ExternalAIEmphasisSession()
    @State private var selectedTab: AISettingsTab = .correctionNotes
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    init(
        captions: [SubtitleSegment],
        sourceRevision: Int,
        sourceFPS: Double = FrameClockSync.defaultFPS,
        currentLanguageTag: String?,
        correctionNoteModel: WordCorrectionNoteEditorViewModel,
        onApplyWordCorrections: @escaping (String?, WordCorrectionNote?) -> Void,
        onApplySubtitleLearningProposalBatch: @escaping (
            SubtitleLearningReviewedProposalBatch
        ) -> Bool = { _ in false },
        onPrepareEnglishTranslation: @escaping () -> Void,
        onDraftChanged: @escaping (Bool) -> Void,
        localModelPresentation: AISettingsLocalModelPresentation = .unavailable,
        onSelectLocalModel: @escaping (String) -> Void = { _ in },
        onInstallLocalModel: @escaping () -> Void = {},
        onCancelLocalModelDownload: @escaping () -> Void = {},
        onDeleteLocalModel: @escaping () -> Void = {},
        externalAIProjectURL: URL? = nil
    ) {
        self.captions = captions
        self.sourceRevision = sourceRevision
        self.sourceFPS = sourceFPS
        self.currentLanguageTag = currentLanguageTag
        self.correctionNoteModel = correctionNoteModel
        self.onApplyWordCorrections = onApplyWordCorrections
        self.onApplySubtitleLearningProposalBatch = onApplySubtitleLearningProposalBatch
        self.onPrepareEnglishTranslation = onPrepareEnglishTranslation
        self.onDraftChanged = onDraftChanged
        self.localModelPresentation = localModelPresentation
        self.onSelectLocalModel = onSelectLocalModel
        self.onInstallLocalModel = onInstallLocalModel
        self.onCancelLocalModelDownload = onCancelLocalModelDownload
        self.onDeleteLocalModel = onDeleteLocalModel
        self.externalAIProjectURL = externalAIProjectURL
        // Autoclosure: the manifest is read once, not on every body pass.
        _externalAIConnection = StateObject(
            wrappedValue: ExternalAIConnectionCoordinator(
                projectID: externalAIProjectURL.map(FinalierProjectPaths.projectID(for:))
            )
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            CompactPopupSegmentedControl(
                items: AISettingsTab.allCases,
                selectedItem: selectedTab,
                title: tabTitle,
                showsPremiumBadge: { _ in false },
                accessibilityIdentifier: { tab in
                    "button.settings.ai.tab.\(tab.rawValue)"
                },
                isEnabled: { tab in
                    tab.isEnabled(
                        connectionPreviewEnabled: EditorSettingsPopupView.showsExternalAIConnectionPreview
                    )
                },
                onSelect: { selectedTab = $0 }
            )

            Group {
                switch selectedTab {
                case .apiKeys:
                    apiKeysContent
                case .agentConnection:
                    providerContent
                case .apiConnection:
                    AISettingsSpeechAPIStatusSectionView()
                case .subtitleLearning, .correctionNotes:
                    SubtitleLearningHostView(
                        activeTab: selectedTab,
                        captions: captions,
                        subtitleSourceRevision: sourceRevision,
                        sourceFPS: sourceFPS,
                        currentLanguageTag: currentLanguageTag,
                        correctionNoteModel: correctionNoteModel,
                        onApplyWordCorrections: onApplyWordCorrections,
                        onApplySubtitleLearningProposalBatch:
                            onApplySubtitleLearningProposalBatch,
                        onPrepareEnglishTranslation: onPrepareEnglishTranslation
                    )
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .padding(.bottom, EditorSettingsPopupView.Metrics.panelPadding)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai")
        .onAppear {
            onDraftChanged(correctionNoteModel.hasUnsavedChanges)
        }
        .onChange(of: correctionNoteModel.hasUnsavedChanges) { _, value in
            onDraftChanged(value)
        }
        .onChange(of: externalAIProjectURL) { _, url in
            externalAIConnection.updateProject(url.map(FinalierProjectPaths.projectID(for:)))
        }
    }

    /// AITAB1213: one list of the user's own keys. The cloud recognition
    /// cards are the ones Settings > System shows while the AI tab is closed.
    private var apiKeysContent: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            SettingsPopupSectionLabel(
                title: appUILocalization.text(AppUIStrings.settingsAIAPIKeysTabTitle)
            )
            Text(appUILocalization.text(AppUIStrings.settingsAIAPIKeysDetail))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(AISettingsAPIKeyEntry.allCases, id: \.self) { entry in
                if let provider = entry.cloudSTTProvider {
                    if SettingsCloudKeySectionPlacement.shows(
                        .aiAPIKeys,
                        connectionPreviewEnabled: EditorSettingsPopupView.showsExternalAIConnectionPreview
                    ) {
                        CartesiaInkSettingsSectionView(
                            provider: provider,
                            showsSectionLabel: false,
                            credentials: CartesiaInkKeychainCredentialStore(provider: provider)
                        )
                    }
                } else {
                    ExternalAIConnectionSectionView(
                        coordinator: externalAIConnection,
                        showsKeyOnly: true
                    )
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.api_keys")
    }

    private var providerContent: some View {
        VStack(alignment: .leading, spacing: EditorSettingsPopupView.Metrics.rowSpacing) {
            ExternalAIConnectionSectionView(coordinator: externalAIConnection)

            // ELB1212A01: cloud recognition keys moved to Settings > System.

            ExternalAIPolishSectionView(
                session: externalAIPolish,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: nil, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAISpeakerReviewSectionView(
                session: externalAISpeakerReview,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: nil, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAIGlossarySectionView(
                session: externalAIGlossary,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: currentLanguageTag, projectID: externalAIConnection.projectID,
                    knownWords: correctionNoteModel.knownGlossaryWords,
                    addGlossary: { [correctionNoteModel] data in
                        correctionNoteModel.addReviewedGlossary(data: data)
                    }
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAISoundDescriptionSectionView(
                session: externalAISound,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: currentLanguageTag, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAIPublishingSectionView(
                session: externalAIPublishing,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: currentLanguageTag, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAIShortsSectionView(
                session: externalAIShorts,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: currentLanguageTag, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAIEmphasisSectionView(
                session: externalAIEmphasis,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: currentLanguageTag, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            ExternalAITranscriptQuestionSectionView(
                session: externalAIQuestion,
                document: .init(
                    captions: captions, revision: sourceRevision,
                    language: currentLanguageTag, projectID: externalAIConnection.projectID
                ),
                hasStoredKey: externalAIConnection.hasStoredKey
            )

            SettingsPopupCard {
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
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
            }

            SettingsPopupSectionLabel(
                title: appUILocalization.text(
                    AppUIStrings.settingsAIProvidersSectionTitle
                )
            )

            ForEach(coordinator.state.providerRows) { row in
                AISettingsProviderRowView(
                    row: row,
                    localization: appUILocalization,
                    localModelPresentation: row.id == .downloadedLocalLLM
                        ? localModelPresentation
                        : nil,
                    onSelectLocalModel: onSelectLocalModel,
                    onInstallLocalModel: onInstallLocalModel,
                    onCancelLocalModelDownload: onCancelLocalModelDownload,
                    onDeleteLocalModel: onDeleteLocalModel
                )
            }
        }
    }

    private func tabTitle(_ tab: AISettingsTab) -> String {
        appUILocalization.text(tab.titleSource)
    }
}

private struct AISettingsProviderRowView: View {
    let row: AISettingsProviderRow
    let localization: AppUILocalization
    let localModelPresentation: AISettingsLocalModelPresentation?
    let onSelectLocalModel: (String) -> Void
    let onInstallLocalModel: () -> Void
    let onCancelLocalModelDownload: () -> Void
    let onDeleteLocalModel: () -> Void

    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    var body: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.rowSpacing) {
                HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.rowSpacing) {
                    Text(localization.text(providerTitleSource))
                        .font(.system(
                            size: TaptionTypographyMetrics.panelTitleFontSize,
                            weight: .semibold
                        ))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)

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
                    HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.rowSpacing) {
                        Text(localization.text(capabilityTitleSource(capability)))
                            .font(.system(
                                size: TaptionTypographyMetrics.bodyFontSize,
                                weight: .medium
                            ))
                            .foregroundStyle(editorInterfaceSettings.palette.primaryText)

                        Spacer(minLength: TaptionPopupMetrics.rowSpacing)

                        availabilityBadge(row.availability(for: capability), compact: true)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(
                        "row.settings.ai.provider.\(row.id.rawValue).capability.\(capability.rawValue)"
                    )
                }

                if let localModelPresentation {
                    AISettingsProviderModelActionsView(
                        presentation: localModelPresentation,
                        localization: localization,
                        onSelectModel: onSelectLocalModel,
                        onInstall: onInstallLocalModel,
                        onCancel: onCancelLocalModelDownload,
                        onDelete: onDeleteLocalModel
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
        case .claude:
            return AppUIStrings.settingsAIProviderClaudeTitle
        case .chatGPTOpenAI:
            return AppUIStrings.settingsAIProviderChatGPTOpenAITitle
        case .gemini:
            return AppUIStrings.settingsAIProviderGeminiTitle
        case .muse:
            return AppUIStrings.settingsAIProviderMuseTitle
        case .pickle:
            return AppUIStrings.settingsAIProviderPickleTitle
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
        case .claude:
            return AppUIStrings.settingsAIProviderClaudeDetail
        case .chatGPTOpenAI:
            return AppUIStrings.settingsAIProviderChatGPTOpenAIDetail
        case .gemini:
            return AppUIStrings.settingsAIProviderGeminiDetail
        case .muse, .pickle:
            return AppUIStrings.settingsAIProviderPlannedDetail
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
            .padding(
                .horizontal,
                compact
                    ? TaptionDesignMetrics.microSpacing
                    : TaptionDesignMetrics.compactSpacing
            )
            .frame(minHeight: EditorSettingsPopupView.Metrics.valueBadgeHeight)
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
