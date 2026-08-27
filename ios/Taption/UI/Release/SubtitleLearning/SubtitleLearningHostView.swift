import SwiftUI

/// Navigation host reached from Settings. It owns the learning and correction
/// note models for the lifetime of the sheet while the editor remains the sole
/// owner of canonical subtitle mutations.
struct SubtitleLearningHostView: View {
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let captions: [SubtitleSegment]
    let subtitleSourceRevision: Int
    let currentLanguageTag: String?
    let onApplyWordCorrections: (String?) -> Void
    let onPrepareEnglishTranslation: () -> Void
    let onDismiss: () -> Void

    @StateObject private var model: SubtitleLearningViewModel
    @State private var showsCorrectionNote = false

    init(
        captions: [SubtitleSegment],
        subtitleSourceRevision: Int,
        currentLanguageTag: String?,
        onApplyWordCorrections: @escaping (String?) -> Void,
        onPrepareEnglishTranslation: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.captions = captions
        self.subtitleSourceRevision = subtitleSourceRevision
        self.currentLanguageTag = currentLanguageTag
        self.onApplyWordCorrections = onApplyWordCorrections
        self.onPrepareEnglishTranslation = onPrepareEnglishTranslation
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
                let popupLayout = PopupViewportPolicy.primaryEditorLayout(
                    compact: horizontalSizeClass == .compact,
                    viewport: proxy.size
                )

                ZStack {
                    PrimaryEditorPopupScrim(
                        color: palette.overlayScrim,
                        onDismiss: onDismiss
                    )

                    VStack(alignment: .leading, spacing: popupLayout.stackSpacing) {
                        learningHeader(compact: popupLayout.compact)

                        SubtitleLearningView(
                            model: model,
                            captionsForTraining: captionsForTraining,
                            sourceRevision: subtitleSourceRevision,
                            onEditCorrectionNote: { showsCorrectionNote = true }
                        )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        bilingualExportCard(compact: popupLayout.compact)
                    }
                    .padding(popupLayout.panelInset)
                    .frame(
                        width: popupLayout.panelSize.width,
                        height: popupLayout.panelSize.height,
                        alignment: .topLeading
                    )
                    .taptionMainScreenPopupChrome(palette: palette)
                    .accessibilityIdentifier("panel.subtitle_learning")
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
        .accessibilityIdentifier("popup.subtitle_learning")
    }

    @ViewBuilder
    private func learningHeader(compact: Bool) -> some View {
        if compact {
            VStack(spacing: PopupViewportPolicy.primaryEditorConstrainedStackSpacing) {
                learningTitleAndClose

                HStack(spacing: PopupViewportPolicy.primaryEditorConstrainedStackSpacing) {
                    learningActions
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        } else {
            HStack(spacing: PopupViewportPolicy.primaryEditorStackSpacing) {
                learningTitle

                Spacer(minLength: 0)

                learningActions
                learningCloseButton
            }
            .frame(height: PopupViewportPolicy.primaryEditorHeaderHeight)
        }
    }

    private var learningTitleAndClose: some View {
        HStack(spacing: PopupViewportPolicy.primaryEditorStackSpacing) {
            learningTitle
            Spacer(minLength: 0)
            learningCloseButton
        }
        .frame(height: PopupViewportPolicy.primaryEditorHeaderHeight)
    }

    private var learningTitle: some View {
        Text(appUILocalization.text("Subtitle Learning"))
            .font(.system(
                size: TaptionTypographyMetrics.screenTitleFontSize,
                weight: .semibold
            ))
            .foregroundStyle(editorInterfaceSettings.palette.primaryText)
    }

    @ViewBuilder
    private var learningActions: some View {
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
    }

    private var learningCloseButton: some View {
        Button(action: onDismiss) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .semibold))
                .frame(
                    width: PopupViewportPolicy.primaryEditorHeaderHeight,
                    height: PopupViewportPolicy.primaryEditorHeaderHeight
                )
        }
        .buttonStyle(.plain)
        .foregroundStyle(editorInterfaceSettings.palette.chromeInk(0.82))
        .background(editorInterfaceSettings.palette.subtleControlFill)
        .taptionSoftControlChrome(
            border: editorInterfaceSettings.palette.chromeOutline(0.14)
        )
        .accessibilityLabel(appUILocalization.text("Close"))
        .accessibilityIdentifier("button.subtitle_learning.close")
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

    private func learningHeaderButton(
        title: String,
        accessibilityID: String,
        action: @escaping () -> Void
    ) -> some View {
        SettingsPopupFooterActionButton(
            title: title,
            accessibilityID: accessibilityID,
            isProminent: false,
            action: action
        )
    }

    private func captionsForTraining(language: String) -> [SubtitleSegment] {
        language == SubtitleLearningRuntime.languageKey(for: currentLanguageTag) ? captions : []
    }
}
