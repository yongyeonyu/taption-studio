import Foundation
import Combine

/// View model for the 단어교정노트 editor. Foundation/Combine only. Every mutation
/// persists immediately through the store; import merges fail-closed.
@MainActor
public final class WordCorrectionNoteEditorViewModel: ObservableObject {
    @Published public private(set) var rules: [WordCorrectionRule] = []
    @Published public var lastMessage: String?

    private let store: WordCorrectionNoteStore
    private var note: WordCorrectionNote

    public init(directory: URL) {
        self.store = WordCorrectionNoteStore(directory: directory)
        self.note = store.load()
        self.rules = note.rules
    }

    public func addRule(
        from: String,
        to: String,
        match: WordCorrectionRule.Match = .word,
        caseSensitive: Bool = false,
        scopeLanguage: String? = nil
    ) {
        let trimmed = from.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { lastMessage = "교정할 단어를 입력하세요"; return }
        note.rules.append(
            WordCorrectionRule(
                from: trimmed,
                to: to,
                match: match,
                caseSensitive: caseSensitive,
                scopeLanguage: scopeLanguage?.lowercased()
            )
        )
        persist()
    }

    public func deleteRules(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where note.rules.indices.contains(index) {
            note.rules.remove(at: index)
        }
        persist()
    }

    public func setEnabled(_ enabled: Bool, ruleID: UUID) {
        guard let index = note.rules.firstIndex(where: { $0.id == ruleID }) else { return }
        note.rules[index].enabled = enabled
        persist()
    }

    public func exportJSON() -> Data? {
        try? note.exportedJSON()
    }

    public func importJSON(_ data: Data) {
        do {
            note = try store.importMerging(from: data)
            rules = note.rules
            lastMessage = "가져오기 완료 (\(note.rules.count)개 규칙)"
        } catch {
            lastMessage = "가져오기 실패 — 형식 오류"
        }
    }

    private func persist() {
        do {
            try store.save(note)
            rules = note.rules
        } catch {
            lastMessage = "저장 실패"
        }
    }
}
