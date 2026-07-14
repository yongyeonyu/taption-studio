import Foundation
import Combine

/// View model for the 자막학습 menu. Foundation/Combine only (no SwiftUI) so its
/// logic is testable; the SwiftUI views bind to it. Wraps the custom-policy and
/// correction-note stores.
@MainActor
final class SubtitleLearningViewModel: ObservableObject {
    @Published private(set) var statuses: [SubtitleLearningLanguageStatus] = []
    @Published private(set) var correctionRuleCount: Int = 0
    @Published var lastMessage: String?

    private let customStore: CustomSubtitlePolicyStore
    private let noteStore: WordCorrectionNoteStore
    /// Which built-in policies the shipped registry provides per language.
    private let builtinProvider: (String) -> (lora: Bool, dl: Bool)
    private let languages: [String]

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
    func trainLora(language: String, from targetSegments: [SubtitleSegment]) {
        do {
            if let bundle = try CustomPolicyTrainer.trainAndStoreLora(
                targetSegments: targetSegments,
                language: language,
                store: customStore
            ) {
                lastMessage = bundle.validated
                    ? "Training complete — active (\(Int(bundle.coverage * 100))% coverage)"
                    : "Training complete — validation failed; keeping the built-in policy"
            } else {
                lastMessage = "More caption samples are required."
            }
        } catch {
            lastMessage = "Could not save the trained policy."
        }
        refresh()
    }

    func setCustomEnabled(_ enabled: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setEnabled(enabled, language: language, kind: kind)
        refresh()
    }

    func setUseBuiltin(_ useBuiltin: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setUseBuiltin(useBuiltin, language: language, kind: kind)
        refresh()
    }
}
