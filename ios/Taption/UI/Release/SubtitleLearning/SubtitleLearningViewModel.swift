import Foundation
import Combine

/// View model for the 자막학습 menu. Foundation/Combine only (no SwiftUI) so its
/// logic is testable; the SwiftUI views bind to it. Wraps the custom-policy and
/// correction-note stores.
@MainActor
public final class SubtitleLearningViewModel: ObservableObject {
    @Published public private(set) var statuses: [SubtitleLearningLanguageStatus] = []
    @Published public private(set) var correctionRuleCount: Int = 0
    @Published public var lastMessage: String?

    private let customStore: CustomSubtitlePolicyStore
    private let noteStore: WordCorrectionNoteStore
    /// Which built-in policies the shipped registry provides per language.
    private let builtinProvider: (String) -> (lora: Bool, dl: Bool)
    private let languages: [String]

    public init(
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

    public func refresh() {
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
    public func trainLora(language: String, from targetSegments: [SubtitleSegment]) {
        do {
            if let bundle = try CustomPolicyTrainer.trainAndStoreLora(
                targetSegments: targetSegments,
                language: language,
                store: customStore
            ) {
                lastMessage = bundle.validated
                    ? "학습 완료 — 활성 (\(Int(bundle.coverage * 100))% 커버리지)"
                    : "학습됨 — 검증 미달, 기본 유지"
            } else {
                lastMessage = "샘플이 부족합니다"
            }
        } catch {
            lastMessage = "학습 저장 실패"
        }
        refresh()
    }

    public func setCustomEnabled(_ enabled: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setEnabled(enabled, language: language, kind: kind)
        refresh()
    }

    public func setUseBuiltin(_ useBuiltin: Bool, language: String, kind: SubtitlePolicyKind) {
        _ = try? customStore.setUseBuiltin(useBuiltin, language: language, kind: kind)
        refresh()
    }
}
