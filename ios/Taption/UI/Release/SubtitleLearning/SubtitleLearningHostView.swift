import SwiftUI
import Translation

/// Navigation host reached from Settings. It owns the learning and correction
/// note models for the lifetime of the sheet while the editor remains the sole
/// owner of canonical subtitle mutations.
struct SubtitleLearningHostView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    let captions: [SubtitleSegment]
    let subtitleSourceRevision: Int
    let currentLanguageTag: String?
    let onApplyWordCorrections: (String?) -> Void
    let onInstallBilingualTrack: ([BilingualCaption], Int, String) -> Bool
    let onDismiss: () -> Void

    @StateObject private var model: SubtitleLearningViewModel
    @State private var showsCorrectionNote = false
    @State private var translationTarget = "en"
    @State private var translationConfiguration: TranslationSession.Configuration?
    @State private var pendingTranslation: PendingTranslation?
    @State private var translationStatus: String?

    private struct PendingTranslation: Identifiable {
        let id = UUID()
        let targetLanguage: String
        let sourceLanguage: String?
        let sourceRevision: Int
        let captions: [SourceCaption]
    }

    init(
        captions: [SubtitleSegment],
        subtitleSourceRevision: Int,
        currentLanguageTag: String?,
        onApplyWordCorrections: @escaping (String?) -> Void,
        onInstallBilingualTrack: @escaping ([BilingualCaption], Int, String) -> Bool,
        onDismiss: @escaping () -> Void
    ) {
        self.captions = captions
        self.subtitleSourceRevision = subtitleSourceRevision
        self.currentLanguageTag = currentLanguageTag
        self.onApplyWordCorrections = onApplyWordCorrections
        self.onInstallBilingualTrack = onInstallBilingualTrack
        self.onDismiss = onDismiss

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
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        NavigationStack {
            GeometryReader { proxy in
                let palette = editorInterfaceSettings.palette
                let panelSize = PopupViewportPolicy.panelSize(
                    preferred: CGSize(
                        width: EditorSettingsPopupView.Metrics.regularPopupWidth,
                        height: EditorSettingsPopupView.Metrics.regularPopupHeight
                    ),
                    viewport: proxy.size
                )

                ZStack {
                    palette.overlayScrim
                        .ignoresSafeArea()
                        .onTapGesture(perform: onDismiss)

                    VStack(alignment: .leading, spacing: 8) {
                        learningHeader

                        SubtitleLearningView(
                            model: model,
                            captionsForTraining: captionsForTraining,
                            sourceRevision: subtitleSourceRevision,
                            onEditCorrectionNote: { showsCorrectionNote = true }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        bilingualExportCard
                    }
                    .padding(8)
                    .frame(
                        width: panelSize.width,
                        height: panelSize.height,
                        alignment: .topLeading
                    )
                    .background(palette.popupBackground)
                    .clipShape(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                            style: .continuous
                        )
                    )
                    .overlay(
                        RoundedRectangle(
                            cornerRadius: TaptionDesignMetrics.popupCornerRadius,
                            style: .continuous
                        )
                        .stroke(palette.cardBorder, lineWidth: 1)
                    )
                    .shadow(
                        color: palette.floatingCardShadow,
                        radius: TaptionDesignMetrics.popupShadowRadius,
                        x: 0,
                        y: TaptionDesignMetrics.popupShadowOffsetY
                    )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showsCorrectionNote) {
                WordCorrectionNoteEditorView(
                    model: WordCorrectionNoteEditorViewModel(
                        directory: ContentViewModel.wordCorrectionNoteDirectory(),
                        language: SubtitleLearningRuntime.languageKey(for: currentLanguageTag)
                    )
                )
                .toolbar(.visible, for: .navigationBar)
            }
        }
        .translationTask(translationConfiguration) { session in
            await translatePendingCaptions(with: session)
        }
        .accessibilityIdentifier("popup.subtitle_learning")
    }

    private var learningHeader: some View {
        HStack(spacing: 8) {
            Text(appUILocalization.text("Subtitle Learning"))
                .font(.system(
                    size: TaptionTypographyMetrics.screenTitleFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.primaryText)

            Spacer(minLength: 0)

            learningHeaderButton(
                title: appUILocalization.text("Re-apply Corrections"),
                accessibilityID: "button.subtitle_learning.reapply"
            ) {
                onApplyWordCorrections(currentLanguageTag)
            }

            learningHeaderButton(
                title: appUILocalization.text("Correction Note"),
                accessibilityID: "button.subtitle_learning.correction_note.header"
            ) {
                showsCorrectionNote = true
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
            }
            .buttonStyle(.plain)
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.82))
            .accessibilityLabel(appUILocalization.text("Close"))
            .accessibilityIdentifier("button.subtitle_learning.close")
        }
    }

    private var bilingualExportCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TextField(
                    appUILocalization.text("Translation target (for example, en or ja)"),
                    text: $translationTarget
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .regular
                ))
                .padding(.horizontal, 10)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.subtleControlFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )

                Button(appUILocalization.text("Prepare Bilingual Export")) {
                    prepareTranslation()
                }
                .buttonStyle(.plain)
                .font(.system(
                    size: TaptionTypographyMetrics.buttonFontSize,
                    weight: .semibold
                ))
                .foregroundStyle(editorInterfaceSettings.palette.accentOnPrimary)
                .padding(.horizontal, 12)
                .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(editorInterfaceSettings.palette.accentPrimaryStrongFill)
                .clipShape(
                    RoundedRectangle(
                        cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                        style: .continuous
                    )
                )
                .accessibilityIdentifier("button.subtitle_learning.prepare_bilingual")
            }

            Text(appUILocalization.text("Translation is prepared off the editing path. SRT and FCPXML exports keep the original line above the translated line."))
                .font(.system(
                    size: TaptionTypographyMetrics.metadataFontSize,
                    weight: .regular
                ))
                .foregroundStyle(editorInterfaceSettings.palette.mutedText)

            if let translationStatus {
                Text(appUILocalization.text(translationStatus))
                    .font(.system(
                        size: TaptionTypographyMetrics.metadataFontSize,
                        weight: .regular
                    ))
                    .foregroundStyle(editorInterfaceSettings.palette.mutedText)
            }
        }
        .padding(12)
        .background(editorInterfaceSettings.palette.chromeWash(0.035))
        .clipShape(
            RoundedRectangle(
                cornerRadius: TaptionDesignMetrics.cardCornerRadius,
                style: .continuous
            )
        )
    }

    private func learningHeaderButton(
        title: String,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(title, action: action)
            .buttonStyle(.plain)
            .font(.system(
                size: TaptionTypographyMetrics.buttonFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.82))
            .padding(.horizontal, 10)
            .frame(height: TaptionControlMetrics.minimumTouchTargetHeight)
            .background(editorInterfaceSettings.palette.subtleControlFill)
            .clipShape(
                RoundedRectangle(
                    cornerRadius: TaptionDesignMetrics.controlCornerRadius,
                    style: .continuous
                )
            )
            .accessibilityIdentifier(accessibilityID)
    }

    private func captionsForTraining(language: String) -> [SubtitleSegment] {
        language == SubtitleLearningRuntime.languageKey(for: currentLanguageTag) ? captions : []
    }

    private func prepareTranslation() {
        let target = translationTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        let sources = captions.compactMap { segment -> SourceCaption? in
            guard !segment.isGap else { return nil }
            return SourceCaption(
                id: segment.id,
                start: segment.start,
                end: segment.end,
                text: segment.text
            )
        }
        guard !sources.isEmpty else {
            translationStatus = AppUIStrings.subtitleLearningNoCaptionsMessage
            return
        }
        pendingTranslation = PendingTranslation(
            targetLanguage: target,
            sourceLanguage: currentLanguageTag,
            sourceRevision: subtitleSourceRevision,
            captions: sources
        )
        translationStatus = AppUIStrings.subtitleLearningPreparingTranslationMessage
        let source = Locale.Language(
            identifier: TranslateStage.translationLanguageID(currentLanguageTag)
        )
        let destination = Locale.Language(
            identifier: TranslateStage.translationLanguageID(target)
        )
        if translationConfiguration?.source == source,
           translationConfiguration?.target == destination {
            translationConfiguration?.invalidate()
        } else {
            translationConfiguration = TranslationSession.Configuration(
                source: source,
                target: destination
            )
        }
    }

    private func translatePendingCaptions(with session: TranslationSession) async {
        guard let request = pendingTranslation else { return }
        do {
            try await session.prepareTranslation()
        } catch {
            guard pendingTranslation?.id == request.id else { return }
            translationStatus = AppUIStrings.subtitleLearningTranslationUnavailableMessage
            return
        }
        let stage = TranslateStage(targetLanguage: request.targetLanguage, session: session)
        let translated = await BilingualSubtitleTrackBuilder.build(
            request.captions,
            using: stage,
            sourceLanguage: request.sourceLanguage
        )
        guard pendingTranslation?.id == request.id else { return }
        let translatedCount = translated.filter {
            !$0.translatedText.isEmpty && $0.translatedText != $0.sourceText
        }.count
        let installed = onInstallBilingualTrack(
            translated,
            request.sourceRevision,
            request.targetLanguage
        )
        translationStatus = if installed {
            translatedCount > 0
                ? AppUIStrings.subtitleLearningBilingualReadyMessage(translatedCount)
                : AppUIStrings.subtitleLearningOriginalCaptionsMessage
        } else {
            AppUIStrings.subtitleLearningCaptionsChangedMessage
        }
        pendingTranslation = nil
    }
}
