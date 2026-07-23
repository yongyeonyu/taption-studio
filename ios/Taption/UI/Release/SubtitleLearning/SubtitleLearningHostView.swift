import SwiftUI
import Translation

/// Navigation host reached from Settings. It owns the learning and correction
/// note models for the lifetime of the sheet while the editor remains the sole
/// owner of canonical subtitle mutations.
struct SubtitleLearningHostView: View {
    @Environment(\.appUILocalization) private var appUILocalization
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
            SubtitleLearningView(
                model: model,
                captionsForTraining: captionsForTraining,
                sourceRevision: subtitleSourceRevision,
                onEditCorrectionNote: { showsCorrectionNote = true }
            )
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    HStack {
                        TextField(appUILocalization.text("Translation target (for example, en or ja)"), text: $translationTarget)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        Button(appUILocalization.text("Prepare Bilingual Export")) {
                            prepareTranslation()
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("button.subtitle_learning.prepare_bilingual")
                    }
                    Text(appUILocalization.text("Translation is prepared off the editing path. SRT and FCPXML exports keep the original line above the translated line."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let translationStatus {
                        Text(appUILocalization.text(translationStatus))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .background(.thinMaterial)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(appUILocalization.text("Close"), action: onDismiss)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button(appUILocalization.text("Re-apply Corrections")) {
                        onApplyWordCorrections(currentLanguageTag)
                    }
                    Button(appUILocalization.text("Correction Note")) {
                        showsCorrectionNote = true
                    }
                }
            }
            .navigationDestination(isPresented: $showsCorrectionNote) {
                WordCorrectionNoteEditorView(
                    model: WordCorrectionNoteEditorViewModel(
                        directory: ContentViewModel.wordCorrectionNoteDirectory(),
                        language: SubtitleLearningRuntime.languageKey(for: currentLanguageTag)
                    )
                )
            }
        }
        .translationTask(translationConfiguration) { session in
            await translatePendingCaptions(with: session)
        }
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
