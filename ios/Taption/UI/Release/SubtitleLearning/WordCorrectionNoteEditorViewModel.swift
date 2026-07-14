import Foundation
import Combine

/// View model for the 단어교정노트 editor. Foundation/Combine only. Every mutation
/// persists immediately through the store; import merges fail-closed.
@MainActor
final class WordCorrectionNoteEditorViewModel: ObservableObject {
    @Published private(set) var rules: [WordCorrectionRule] = []
    @Published private(set) var suggestions: [WordCorrectionRule] = []
    @Published var autoApplyAfterRecognition: Bool
    @Published var lastMessage: String?

    private let store: WordCorrectionNoteStore
    private let suggestionStore: CorrectionSuggestionStore
    private let language: String?
    private var note: WordCorrectionNote

    init(directory: URL, language: String? = nil) {
        self.store = WordCorrectionNoteStore(directory: directory)
        self.suggestionStore = CorrectionSuggestionStore(directory: directory)
        self.language = language
        self.note = store.load()
        self.rules = note.rules
        self.autoApplyAfterRecognition = SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition
        refreshSuggestions()
    }

    func addRule(
        from: String,
        to: String,
        match: WordCorrectionRule.Match = .word,
        caseSensitive: Bool = false,
        scopeLanguage: String? = nil
    ) {
        let trimmed = from.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { lastMessage = "Enter the text to correct."; return }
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

    func deleteRules(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where note.rules.indices.contains(index) {
            note.rules.remove(at: index)
        }
        persist()
    }

    func setEnabled(_ enabled: Bool, ruleID: UUID) {
        guard let index = note.rules.firstIndex(where: { $0.id == ruleID }) else { return }
        note.rules[index].enabled = enabled
        persist()
    }

    func setAutoApplyAfterRecognition(_ enabled: Bool) {
        autoApplyAfterRecognition = enabled
        SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition = enabled
    }

    func acceptSuggestion(_ rule: WordCorrectionRule) {
        guard !note.rules.contains(where: { $0.contentKey == rule.contentKey }) else {
            refreshSuggestions()
            return
        }
        note.rules.append(rule)
        var accumulator = suggestionStore.load()
        accumulator.dismiss(from: rule.from, to: rule.to)
        suggestionStore.save(accumulator)
        persist()
        refreshSuggestions()
    }

    func dismissSuggestion(_ rule: WordCorrectionRule) {
        var accumulator = suggestionStore.load()
        accumulator.dismiss(from: rule.from, to: rule.to)
        suggestionStore.save(accumulator)
        refreshSuggestions()
    }

    func exportJSON() -> Data? {
        try? note.exportedJSON()
    }

    func importJSON(_ data: Data) {
        do {
            note = try store.importMerging(from: data)
            rules = note.rules
            lastMessage = "Import complete (\(note.rules.count) rules)."
            refreshSuggestions()
        } catch {
            lastMessage = "Import failed — invalid format."
        }
    }

    private func persist() {
        do {
            try store.save(note)
            rules = note.rules
        } catch {
            lastMessage = "Could not save the correction note."
        }
    }

    private func refreshSuggestions() {
        suggestions = suggestionStore.load().suggestions(
            existingNote: note,
            language: language
        )
    }
}
