import SwiftUI
import PhotosUI
import TaptionSubtitleLearningKit
import UniformTypeIdentifiers

/// Shared content host for the AI Settings learning tabs. It owns the learning
/// model while the Settings popup owns the correction-note draft model and its
/// parent Apply/Cancel lifetime.
struct SubtitleLearningHostView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let activeTab: AISettingsTab
    let captions: [SubtitleSegment]
    let subtitleSourceRevision: Int
    let sourceFPS: Double
    let currentLanguageTag: String?
    let correctionNoteModel: WordCorrectionNoteEditorViewModel
    let onApplyWordCorrections: (String?, WordCorrectionNote?) -> Void
    let onApplySubtitleLearningProposalBatch: (SubtitleLearningReviewedProposalBatch) -> Bool
    let onPrepareEnglishTranslation: () -> Void

    @StateObject private var model: SubtitleLearningViewModel
    @StateObject private var datasetPicker: SubtitleLearningDatasetPickerCoordinator
    @StateObject private var proposalCoordinator: SubtitleLearningProposalCoordinator
    @State private var isAddLanguagePresented = false
    @State private var languageDraft = ""
    @State private var isResetLearningDataPresented = false
    @State private var isProposalReviewExpanded = false

    init(
        activeTab: AISettingsTab,
        captions: [SubtitleSegment],
        subtitleSourceRevision: Int,
        sourceFPS: Double = FrameClockSync.defaultFPS,
        currentLanguageTag: String?,
        correctionNoteModel: WordCorrectionNoteEditorViewModel,
        onApplyWordCorrections: @escaping (String?, WordCorrectionNote?) -> Void,
        onApplySubtitleLearningProposalBatch: @escaping (
            SubtitleLearningReviewedProposalBatch
        ) -> Bool = { _ in false },
        onPrepareEnglishTranslation: @escaping () -> Void
    ) {
        self.activeTab = activeTab
        self.captions = captions
        self.subtitleSourceRevision = subtitleSourceRevision
        self.sourceFPS = sourceFPS
        self.currentLanguageTag = currentLanguageTag
        self.correctionNoteModel = correctionNoteModel
        self.onApplyWordCorrections = onApplyWordCorrections
        self.onApplySubtitleLearningProposalBatch = onApplySubtitleLearningProposalBatch
        self.onPrepareEnglishTranslation = onPrepareEnglishTranslation

        let currentLanguage = SubtitleLearningRuntime.languageKey(for: currentLanguageTag)
        let languages = Array(Set(SubtitleLearningRuntime.shippedLanguages + [currentLanguage]))
            .filter { $0 != "und" }
            .sorted()
        _model = StateObject(
            wrappedValue: SubtitleLearningViewModel(
                directory: ContentViewModel.wordCorrectionNoteDirectory(),
                languages: languages.isEmpty ? ["kor"] : languages,
                builtinProvider: SubtitleLearningRuntime.builtinAvailability
            )
        )
        _datasetPicker = StateObject(
            wrappedValue: SubtitleLearningDatasetPickerCoordinator()
        )
        _proposalCoordinator = StateObject(
            wrappedValue: SubtitleLearningProposalCoordinator()
        )
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        Group {
            switch activeTab {
            case .apiKeys, .agentConnection, .apiConnection:
                EmptyView()
            case .subtitleLearning:
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                    reapplyCorrectionsCard
                    SubtitleLearningView(
                        model: model,
                        captionsForTraining: captionsForTraining,
                        sourceRevision: subtitleSourceRevision,
                        onAddLanguage: { isAddLanguagePresented = true }
                    )
                    datasetCard
                    proposalCard
                    bilingualExportCard(compact: horizontalSizeClass == .compact)
                }
            case .correctionNotes:
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                    reapplyCorrectionsCard
                    WordCorrectionNoteEditorView(model: correctionNoteModel)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("section.settings.ai.\(activeTab.rawValue)")
        .onAppear { model.observeSourceRevision(subtitleSourceRevision) }
        .onChange(of: subtitleSourceRevision) { _, revision in
            model.observeSourceRevision(revision)
            proposalCoordinator.invalidateIfStale(sourceRevision: revision)
            isProposalReviewExpanded = false
        }
        .onChange(of: datasetPicker.selectedPhotoItems) { _, items in
            datasetPicker.handlePhotoSelection(items)
            prepareDatasetIfReady()
        }
        .onChange(of: datasetPicker.pairedSubtitleURL) { _, _ in
            prepareDatasetIfReady()
        }
        .fileImporter(
            isPresented: $datasetPicker.isFileImporterPresented,
            allowedContentTypes: datasetPicker.sourceContentTypes,
            allowsMultipleSelection: true
        ) { result in
            datasetPicker.handleFileImport(result)
            prepareDatasetIfReady()
        }
        .fileImporter(
            isPresented: $datasetPicker.isPairedSubtitleImporterPresented,
            allowedContentTypes: datasetPicker.subtitleContentTypes,
            allowsMultipleSelection: false
        ) { result in
            datasetPicker.handlePairedSubtitleImport(result)
            prepareDatasetIfReady()
        }
        .fileImporter(
            isPresented: $datasetPicker.isArtifactImporterPresented,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            importArtifact(result)
        }
        .fileExporter(
            isPresented: $datasetPicker.isDatasetExporterPresented,
            document: datasetPicker.datasetDocument,
            contentTypes: [.json],
            defaultFilename: "subtitle-learning-dataset.json"
        ) { _ in }
        .photosPicker(
            isPresented: $datasetPicker.isPhotosPickerPresented,
            selection: $datasetPicker.selectedPhotoItems,
            maxSelectionCount: 1,
            matching: .videos
        )
        .alert(
            appUILocalization.text(AppUIStrings.settingsSubtitleLearningAddLanguageTitle),
            isPresented: $isAddLanguagePresented
        ) {
            TextField(
                appUILocalization.text(AppUIStrings.settingsVoiceInputLanguageTitle),
                text: $languageDraft
            )
            Button(appUILocalization.text(AppUIStrings.settingsSubtitleLearningAddLanguageTitle)) {
                _ = model.addLanguage(languageDraft)
                languageDraft = ""
            }
            Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {
                languageDraft = ""
            }
        } message: {
            Text(appUILocalization.text(AppUIStrings.settingsSubtitleLearningAddLanguageDetail))
        }
        .taptionConfirmationMenu(
            appUILocalization.text(AppUIStrings.settingsSubtitleLearningRemoveResetTitle),
            isPresented: $isResetLearningDataPresented,
            titleVisibility: .visible
        ) {
            Button(appUILocalization.text(AppUIStrings.settingsSubtitleLearningRemoveResetTitle), role: .destructive) {
                _ = model.resetLearningData()
            }
            Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {}
        }
    }

    private var reapplyCorrectionsCard: some View {
        SettingsPopupCard {
            HStack {
                SettingsPopupSectionLabel(
                    title: appUILocalization.text("Correction Rules")
                )
                Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                SettingsPopupFooterActionButton(
                    title: appUILocalization.text("Re-apply Corrections"),
                    accessibilityID: "button.subtitle_learning.reapply",
                    isProminent: false
                ) {
                    onApplyWordCorrections(currentLanguageTag, correctionNoteModel.applicationNote)
                }
            }
        }
    }

    private var datasetCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: PopupViewportPolicy.primaryEditorStackSpacing) {
                HStack {
                    SettingsPopupSectionLabel(
                        title: appUILocalization.text(AppUIStrings.settingsSubtitleLearningDatasetTitle)
                    )
                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                    Text(appUILocalization.text(model.artifactStatusTitle))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("value.subtitle_learning.artifact_status")
                }

                Text(
                    appUILocalization.text(
                        AppUIStrings.settingsSubtitleLearningDatasetPairingDetail
                    )
                )
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    sourceButton(
                        title: AppUIStrings.settingsSubtitleLearningCurrentProjectTitle,
                        source: .currentProject,
                        action: {
                            datasetPicker.chooseCurrentProject()
                            prepareDatasetIfReady()
                        }
                    )
                    sourceButton(
                        title: AppUIStrings.settingsSubtitleLearningFilesTitle,
                        source: .files,
                        action: datasetPicker.chooseFiles
                    )
                    sourceButton(
                        title: AppUIStrings.settingsSubtitleLearningPhotosAlbumTitle,
                        source: .photosAlbum,
                        action: datasetPicker.choosePhotosAlbum
                    )
                }

                if datasetPicker.source != .currentProject {
                    HStack {
                        Text(
                            datasetPicker.pairedSubtitleURL?.lastPathComponent
                                ?? appUILocalization.text(AppUIStrings.settingsSubtitleLearningFilesTitle)
                        )
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .lineLimit(1)
                        Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text(AppUIStrings.settingsSubtitleLearningFilesTitle),
                            accessibilityID: "button.subtitle_learning.choose_paired_subtitle",
                            isProminent: false,
                            action: datasetPicker.choosePairedSubtitleFile
                        )
                    }
                }

                if let count = model.datasetManifest?.examples.count {
                    Text(String(count))
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityLabel(
                            appUILocalization.text(AppUIStrings.settingsSubtitleLearningDatasetTitle)
                        )
                        .accessibilityIdentifier("value.subtitle_learning.dataset_count")
                }

                if let pendingArtifactIdentifier = model.pendingArtifactIdentifier {
                    Text(pendingArtifactIdentifier)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .lineLimit(1)
                        .accessibilityIdentifier("value.subtitle_learning.pending_artifact")
                }

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningExportDatasetTitle
                        ),
                        accessibilityID: "button.subtitle_learning.export_dataset",
                        isProminent: true
                    ) {
                        guard let data = model.datasetExportData() else { return }
                        datasetPicker.beginDatasetExport(data)
                    }
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningImportArtifactTitle
                        ),
                        accessibilityID: "button.subtitle_learning.import_artifact",
                        isProminent: false,
                        action: datasetPicker.chooseArtifactImport
                    )
                }

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningVerifyArtifactTitle
                        ),
                        accessibilityID: "button.subtitle_learning.verify_artifact",
                        isProminent: false,
                        action: { _ = model.verifyImportedArtifact() }
                    )
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningActivateArtifactTitle
                        ),
                        accessibilityID: "button.subtitle_learning.activate_artifact",
                        isProminent: false,
                        action: { _ = model.activateImportedArtifact() }
                    )
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningRemoveArtifactTitle
                        ),
                        accessibilityID: "button.subtitle_learning.remove_artifact",
                        isProminent: false,
                        action: { _ = model.removeActiveArtifact() }
                    )
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(AppUIStrings.settingsSubtitleLearningRemoveResetTitle),
                        accessibilityID: "button.subtitle_learning.reset",
                        isProminent: false,
                        action: { isResetLearningDataPresented = true }
                    )
                }
            }
        }
        .accessibilityIdentifier("card.subtitle_learning.dataset")
    }

    private func sourceButton(
        title: String,
        source: SubtitleLearningDatasetSource,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: appUILocalization.text(title),
            accessibilityID: "button.subtitle_learning.source.\(source.rawValue)",
            isProminent: datasetPicker.source == source,
            action: action
        )
    }

    private func prepareDatasetIfReady() {
        model.prepareDataset(
            captions: captions,
            languageTag: currentLanguageTag,
            sourceRevision: subtitleSourceRevision,
            sourceFPS: sourceFPS,
            selection: datasetPicker.selection
        )
    }

    private var proposalCard: some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: PopupViewportPolicy.primaryEditorStackSpacing) {
                HStack {
                    SettingsPopupSectionLabel(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningProposalTitle
                        )
                    )
                    Spacer(minLength: TaptionPopupMetrics.rowSpacing)
                    Text(proposalStatusText)
                        .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                        .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                        .accessibilityIdentifier("value.subtitle_learning.proposal_status")
                }

                Text(
                    appUILocalization.text(
                        AppUIStrings.settingsSubtitleLearningProposalDetail
                    )
                )
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
                .fixedSize(horizontal: false, vertical: true)

                if proposalCoordinator.isRunning {
                    ProgressView(value: proposalCoordinator.progress)
                        .tint(editorInterfaceSettings.palette.accentPrimary)
                        .accessibilityIdentifier("progress.subtitle_learning.proposal")
                }

                if proposalCoordinator.phase == .ready {
                    SettingsPopupFooterActionButton(
                        title: appUILocalization.text(
                            AppUIStrings.settingsSubtitleLearningReviewChangesTitle
                        ),
                        accessibilityID: "button.subtitle_learning.review_proposal",
                        isProminent: false
                    ) {
                        isProposalReviewExpanded.toggle()
                    }
                }

                if isProposalReviewExpanded {
                    LazyVStack(alignment: .leading, spacing: TaptionDesignMetrics.compactSpacing) {
                        ForEach(proposalReviewRows) { row in
                            proposalReviewRow(row)
                        }
                    }
                    .accessibilityIdentifier("list.subtitle_learning.proposal_changes")
                }

                HStack(spacing: TaptionDesignMetrics.compactSpacing) {
                    if proposalCoordinator.isRunning {
                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text(AppUIStrings.commonCancelTitle),
                            accessibilityID: "button.subtitle_learning.cancel_proposal",
                            isProminent: false,
                            action: proposalCoordinator.cancel
                        )
                    } else {
                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text(
                                AppUIStrings.settingsSubtitleLearningGenerateProposalTitle
                            ),
                            accessibilityID: "button.subtitle_learning.generate_proposal",
                            isProminent: proposalCoordinator.phase != .ready
                        ) {
                            isProposalReviewExpanded = false
                            proposalCoordinator.start(
                                captions: captions,
                                sourceRevision: subtitleSourceRevision,
                                sourceFPS: sourceFPS,
                                languageTag: currentLanguageTag
                            )
                        }
                    }

                    if proposalCoordinator.phase == .ready {
                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text(
                                AppUIStrings.autoTranslationManualApplyTitle
                            ),
                            accessibilityID: "button.subtitle_learning.apply_proposal",
                            isProminent: true
                        ) {
                            _ = proposalCoordinator.apply(
                                using: onApplySubtitleLearningProposalBatch
                            )
                            isProposalReviewExpanded = false
                        }
                        SettingsPopupFooterActionButton(
                            title: appUILocalization.text(
                                AppUIStrings.autoTranslationManualClearTitle
                            ),
                            accessibilityID: "button.subtitle_learning.clear_proposal",
                            isProminent: false
                        ) {
                            proposalCoordinator.clear()
                            isProposalReviewExpanded = false
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("card.subtitle_learning.proposal")
    }

    private var proposalStatusText: String {
        switch proposalCoordinator.phase {
        case .idle:
            return appUILocalization.text(AppUIStrings.settingsSubtitleLearningProposalIdleTitle)
        case .running:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningProposalRunningTemplate,
                replacements: [
                    "{percent}": String(Int((proposalCoordinator.progress * 100).rounded()))
                ]
            )
        case .ready:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningProposalReadyTemplate,
                replacements: [
                    "{count}": String(proposalCoordinator.proposedChangeCount)
                ]
            )
        case .noArtifacts:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningNoCompatibleArtifactMessage
            )
        case .noChanges:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningProposalNoChangesMessage
            )
        case .applied:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningProposalAppliedMessage
            )
        case .cancelled:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningProposalCancelledMessage
            )
        case .failed:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningProposalFailedMessage
            )
        }
    }

    private var proposalReviewRows: [SubtitleLearningProposalReviewRow] {
        guard let batch = proposalCoordinator.batch else { return [] }
        return batch.proposals.flatMap { proposal -> [SubtitleLearningProposalReviewRow] in
            let sourceByID = Dictionary(
                uniqueKeysWithValues: proposal.sourceCues.map { ($0.cueID, $0) }
            )
            return proposal.cues.compactMap { change -> SubtitleLearningProposalReviewRow? in
                guard let source = sourceByID[change.cueID] else { return nil }
                return SubtitleLearningProposalReviewRow(
                    id: "\(proposal.proposalID.uuidString):\(change.cueID)",
                    kind: proposal.kind,
                    source: source,
                    change: change
                )
            }
        }
    }

    private func proposalReviewRow(
        _ row: SubtitleLearningProposalReviewRow
    ) -> some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            Text(proposalKindTitle(row.kind))
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            if let text = row.change.text {
                HStack(alignment: .top, spacing: TaptionDesignMetrics.microSpacing) {
                    Text(row.source.text)
                    Image(systemName: "arrow.right")
                    Text(text)
                }
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)
            }
            if row.change.startFrame != nil || row.change.endFrame != nil {
                Text(
                    appUILocalization.text(
                        AppUIStrings.settingsSubtitleLearningProposalFramesTemplate,
                        replacements: [
                            "{start1}": String(row.source.startFrame),
                            "{end1}": String(row.source.endFrame),
                            "{start2}": String(
                                row.change.startFrame ?? row.source.startFrame
                            ),
                            "{end2}": String(row.change.endFrame ?? row.source.endFrame)
                        ]
                    )
                )
                .font(.system(size: TaptionTypographyMetrics.metadataFontSize))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(TaptionDesignMetrics.compactSpacing)
        .background(editorInterfaceSettings.palette.subtleControlFill)
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                style: .continuous
            )
        )
        .accessibilityIdentifier("row.subtitle_learning.proposal.\(row.id)")
    }

    private func proposalKindTitle(_ kind: SubtitleLearningProposalKind) -> String {
        switch kind {
        case .boundaryTiming:
            return appUILocalization.text(
                AppUIStrings.settingsSubtitleLearningBoundaryTimingTitle
            )
        case .llmAdapter:
            return appUILocalization.text(AppUIStrings.settingsSubtitleLearningLLMAdapterTitle)
        case .stylePolicy:
            return appUILocalization.text(AppUIStrings.settingsSubtitleLearningStylePolicyTitle)
        }
    }

    private func importArtifact(_ result: Result<[URL], Error>) {
        guard case let .success(urls) = result,
              let url = urls.first else { return }
        Task {
            _ = await model.importArtifact(from: url)
        }
    }

    @ViewBuilder
    private func bilingualExportCard(compact: Bool) -> some View {
        SettingsPopupCard {
            VStack(alignment: .leading, spacing: PopupViewportPolicy.primaryEditorStackSpacing) {
                if compact {
                    VStack(spacing: PopupViewportPolicy.primaryEditorConstrainedStackSpacing) {
                        translationTargetValue
                        prepareBilingualButton(expandsWidth: true)
                    }
                } else {
                    HStack(spacing: PopupViewportPolicy.primaryEditorStackSpacing) {
                        translationTargetValue
                        prepareBilingualButton(expandsWidth: false)
                    }
                }

                Text(appUILocalization.text("Translation + original places the translation first and the original in parentheses on the second line."))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
        }
    }

    private var translationTargetValue: some View {
        Text(appUILocalization.text("English"))
        .font(.system(
            size: TaptionTypographyMetrics.buttonFontSize,
            weight: .semibold
        ))
        .padding(.horizontal, TaptionDesignMetrics.compactSpacing)
        .settingsPopupValueChrome()
        .accessibilityIdentifier("value.subtitle_learning.translation_target")
    }

    private func prepareBilingualButton(expandsWidth: Bool) -> some View {
        SettingsPopupFooterActionButton(
            title: appUILocalization.text("Prepare Bilingual Export"),
            accessibilityID: "button.subtitle_learning.prepare_bilingual",
            isProminent: true,
            action: onPrepareEnglishTranslation
        )
        .frame(maxWidth: expandsWidth ? .infinity : nil)
    }

    private func captionsForTraining(language: String) -> [SubtitleSegment] {
        language == SubtitleLearningRuntime.languageKey(for: currentLanguageTag) ? captions : []
    }
}

private struct SubtitleLearningProposalReviewRow: Identifiable {
    let id: String
    let kind: SubtitleLearningProposalKind
    let source: SubtitleLearningCueSnapshot
    let change: SubtitleLearningCueChange
}
