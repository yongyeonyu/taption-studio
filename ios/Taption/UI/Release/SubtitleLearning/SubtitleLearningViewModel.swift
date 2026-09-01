import Foundation
import Combine

/// View model for the 자막학습 menu. Foundation/Combine only (no SwiftUI) so its
/// logic is testable; the SwiftUI views bind to it. Wraps the custom-policy and
/// correction-note stores.
@MainActor
final class SubtitleLearningViewModel: ObservableObject {
    @Published private(set) var statuses: [SubtitleLearningLanguageStatus] = []
    @Published private(set) var correctionRuleCount: Int = 0
    @Published private(set) var trainingLanguages: Set<String> = []
    @Published var lastMessage: String?
    @Published private(set) var lastMessageReplacements: [String: String] = [:]

    private let customStore: CustomSubtitlePolicyStore
    private let noteStore: WordCorrectionNoteStore
    /// Which built-in policies the shipped registry provides per language.
    private let builtinProvider: (String) -> (lora: Bool, dl: Bool)
    private let languages: [String]
    private var observedSourceRevision: Int?

    init(
        directory: URL,
        languages: [String],
        builtinProvider: @escaping (String) -> (lora: Bool, dl: Bool)
    ) {
        self.customStore = CustomSubtitlePolicyStore(directory: directory)
        self.noteStore = WordCorrectionNoteStore(directory: directory)
        self.languages = languages.map { $0.lowercased() }
        self.builtinProvider = builtinProvider
        refresh()
    }

    func refresh() {
        statuses = languages.map { language in
            let builtin = builtinProvider(language)
            return SubtitleLearningStatusBuilder.status(
                language: language,
                store: customStore,
                builtinLoraPresent: builtin.lora,
                builtinDLPresent: builtin.dl
            )
        }
        correctionRuleCount = noteStore.load().rules.count
    }

    /// Trains a custom lora for `language` from the user's edited captions and
    /// persists it; the resolver picks it up once it validates.
    func trainLora(
        language: String,
        from targetSegments: [SubtitleSegment],
        expectedSourceRevision: Int
    ) {
        guard let key = CustomSubtitlePolicyLanguageKey.normalized(language),
              !trainingLanguages.contains(key) else {
            return
        }
        trainingLanguages.insert(key)
        setMessage(AppUIStrings.settingsSubtitleLearningTrainingMessage)
        let timedTexts = targetSegments.learningTimedTexts
        Task { @MainActor [weak self] in
            let bundle = await Task.detached(priority: .utility) {
                CustomPolicyTrainer.trainLora(
                    from: timedTexts,
                    language: key
                )
            }.value
            guard let self else { return }
            self.trainingLanguages.remove(key)
            guard self.observedSourceRevision == expectedSourceRevision else {
                self.setMessage(AppUIStrings.settingsSubtitleLearningCaptionsChangedMessage)
                return
            }
            if let bundle {
                do {
                    try self.customStore.store(bundle)
                } catch {
                    self.setMessage(AppUIStrings.settingsSubtitleLearningSaveFailedMessage)
                    self.refresh()
                    return
                }
                if bundle.validated {
                    self.setMessage(
                        AppUIStrings.settingsSubtitleLearningCompleteActiveTemplate,
                        replacements: ["{percent}": String(Int(bundle.coverage * 100))]
                    )
                } else {
                    self.setMessage(AppUIStrings.settingsSubtitleLearningValidationFailedMessage)
                }
            } else {
                self.setMessage(AppUIStrings.settingsSubtitleLearningMoreSamplesMessage)
            }
            self.refresh()
        }
    }

    func isTraining(_ language: String) -> Bool {
        trainingLanguages.contains(language.lowercased())
    }

    func observeSourceRevision(_ revision: Int) {
        observedSourceRevision = revision
    }

    func setCustomEnabled(_ enabled: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setEnabled(enabled, language: language, kind: kind)
        refresh()
    }

    func setUseBuiltin(_ useBuiltin: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setUseBuiltin(useBuiltin, language: language, kind: kind)
        refresh()
    }

    private func setMessage(
        _ source: String,
        replacements: [String: String] = [:]
    ) {
        lastMessage = source
        lastMessageReplacements = replacements
    }
}
