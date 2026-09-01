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
    @Published private(set) var hasUnsavedChanges = false

    private let store: WordCorrectionNoteStore
    private let directory: URL
    private let language: String?
    private let defersPersistence: Bool
    private var note: WordCorrectionNote
    private var baselineNote: WordCorrectionNote
    private var baselineAutoApplyAfterRecognition: Bool
    private var suggestionRefreshTask: Task<Void, Never>?

    init(
        directory: URL,
        language: String? = nil,
        defersPersistence: Bool = false
    ) {
        self.store = WordCorrectionNoteStore(directory: directory)
        self.directory = directory
        self.language = language
        self.defersPersistence = defersPersistence
        self.note = store.load()
        self.baselineNote = note
        self.rules = note.rules
        let autoApplyAfterRecognition = SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition
        self.autoApplyAfterRecognition = autoApplyAfterRecognition
        self.baselineAutoApplyAfterRecognition = autoApplyAfterRecognition
        refreshSuggestions()
    }

    @discardableResult
    func addRule(
        from: String,
        to: String,
        match: WordCorrectionRule.Match = .word,
        caseSensitive: Bool = false,
        scopeLanguage: String? = nil
    ) -> Bool {
        let trimmed = from.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            lastMessage = AppUIStrings.settingsWordCorrectionEnterSourceMessage
            return false
        }
        let previousNote = note
        note.rules.append(
            WordCorrectionRule(
                from: trimmed,
                to: to,
                match: match,
                caseSensitive: caseSensitive,
                scopeLanguage: scopeLanguage?.lowercased()
            )
        )
        guard persist() else {
            note = previousNote
            return false
        }
        return true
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
        if defersPersistence {
            updateDraftState()
        } else {
            SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition = enabled
            baselineAutoApplyAfterRecognition = enabled
            hasUnsavedChanges = false
        }
    }

    @discardableResult
    func commit() -> Bool {
        guard defersPersistence, hasUnsavedChanges else { return true }
        do {
            try store.save(note)
            SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition = autoApplyAfterRecognition
            baselineNote = note
            baselineAutoApplyAfterRecognition = autoApplyAfterRecognition
            hasUnsavedChanges = false
            return true
        } catch {
            lastMessage = AppUIStrings.settingsWordCorrectionSaveFailedMessage
            return false
        }
    }

    func discard() {
        guard defersPersistence else { return }
        note = baselineNote
        rules = note.rules
        autoApplyAfterRecognition = baselineAutoApplyAfterRecognition
        hasUnsavedChanges = false
        lastMessage = nil
        refreshSuggestions()
    }

    func acceptSuggestion(_ rule: WordCorrectionRule) {
        guard !note.rules.contains(where: { $0.contentKey == rule.contentKey }) else {
            refreshSuggestions()
            return
        }
        let previousNote = note
        note.rules.append(rule)
        guard persist() else {
            note = previousNote
            return
        }
        dismissSuggestionKey(rule)
    }

    func dismissSuggestion(_ rule: WordCorrectionRule) {
        dismissSuggestionKey(rule)
    }

    @discardableResult
    private func persist() -> Bool {
        if defersPersistence {
            rules = note.rules
            updateDraftState()
            return true
        }
        do {
            try store.save(note)
            rules = note.rules
            return true
        } catch {
            lastMessage = AppUIStrings.settingsWordCorrectionSaveFailedMessage
            return false
        }
    }

    private func updateDraftState() {
        hasUnsavedChanges = note != baselineNote
            || autoApplyAfterRecognition != baselineAutoApplyAfterRecognition
    }

    private func refreshSuggestions() {
        suggestionRefreshTask?.cancel()
        let note = note
        let language = language
        let directory = directory
        suggestionRefreshTask = Task { @MainActor [weak self] in
            let suggestions = await CorrectionSuggestionPersistence.shared.suggestions(
                existingNote: note,
                language: language,
                directory: directory
            )
            guard !Task.isCancelled else { return }
            self?.suggestions = suggestions
        }
    }

    private func dismissSuggestionKey(_ rule: WordCorrectionRule) {
        suggestionRefreshTask?.cancel()
        let note = note
        let language = language
        let directory = directory
        suggestionRefreshTask = Task { @MainActor [weak self] in
            let suggestions = await CorrectionSuggestionPersistence.shared.dismiss(
                from: rule.from,
                to: rule.to,
                existingNote: note,
                language: language,
                directory: directory
            )
            guard !Task.isCancelled else { return }
            self?.suggestions = suggestions
        }
    }
}
