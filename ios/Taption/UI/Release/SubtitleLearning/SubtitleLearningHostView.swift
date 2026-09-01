import SwiftUI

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
    let currentLanguageTag: String?
    let correctionNoteModel: WordCorrectionNoteEditorViewModel
    let onApplyWordCorrections: (String?) -> Void
    let onPrepareEnglishTranslation: () -> Void

    @StateObject private var model: SubtitleLearningViewModel

    init(
        activeTab: AISettingsTab,
        captions: [SubtitleSegment],
        subtitleSourceRevision: Int,
        currentLanguageTag: String?,
        correctionNoteModel: WordCorrectionNoteEditorViewModel,
        onApplyWordCorrections: @escaping (String?) -> Void,
        onPrepareEnglishTranslation: @escaping () -> Void
    ) {
        self.activeTab = activeTab
        self.captions = captions
        self.subtitleSourceRevision = subtitleSourceRevision
        self.currentLanguageTag = currentLanguageTag
        self.correctionNoteModel = correctionNoteModel
        self.onApplyWordCorrections = onApplyWordCorrections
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
    }

    var body: some View {
        let _ = logKeyboardLifecycleFunction()
        Group {
            switch activeTab {
            case .providers:
                EmptyView()
            case .subtitleLearning:
                VStack(alignment: .leading, spacing: TaptionDesignMetrics.standardSpacing) {
                    reapplyCorrectionsCard
                    SubtitleLearningView(
                        model: model,
                        captionsForTraining: captionsForTraining,
                        sourceRevision: subtitleSourceRevision
                    )
                    bilingualExportCard(compact: horizontalSizeClass == .compact)
                }
            case .correctionNotes:
                WordCorrectionNoteEditorView(model: correctionNoteModel)
            }
        }
        .accessibilityIdentifier("section.settings.ai.\(activeTab.rawValue)")
        .onAppear { model.observeSourceRevision(subtitleSourceRevision) }
        .onChange(of: subtitleSourceRevision) { _, revision in
            model.observeSourceRevision(revision)
        }
    }

    private var reapplyCorrectionsCard: some View {
        SettingsPopupCard {
            HStack {
                SettingsPopupSectionLabel(
                    title: appUILocalization.text("Correction Rules")
                )
                Spacer(minLength: 8)
                SettingsPopupFooterActionButton(
                    title: appUILocalization.text("Re-apply Corrections"),
                    accessibilityID: "button.subtitle_learning.reapply",
                    isProminent: false
                ) {
                    onApplyWordCorrections(currentLanguageTag)
                }
            }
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
