import Foundation
import Combine

/// View model for the 단어교정노트 editor. Foundation/Combine only. Every mutation
/// persists immediately or waits for the parent Apply; import merges fail-closed.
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
    private var acceptedDraftSuggestions: [WordCorrectionRule] = []
    private var suggestionRefreshTask: Task<Void, Never>?
    private var noteObserver: AnyCancellable?

    /// Value snapshot for an explicit re-apply action, without committing the draft.
    var applicationNote: WordCorrectionNote { note }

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
        noteObserver = NotificationCenter.default.publisher(for: .taptionWordCorrectionNoteChanged)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notification in
                guard (notification.object as? URL)?.standardizedFileURL == directory.standardizedFileURL else { return }
                Task { @MainActor [weak self] in self?.reloadStoredRules() }
            }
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
        let replacement = to.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = WordCorrectionRule(from: trimmed, to: replacement, match: .word,
                                      caseSensitive: caseSensitive,
                                      scopeLanguage: WordCorrectionLearningPolicy.languageKey(scopeLanguage ?? language))
        guard match == .word, WordCorrectionLearningPolicy.canAdd(rule, to: note) else {
            lastMessage = AppUIStrings.settingsWordCorrectionEnterSourceMessage
            return false
        }
        let previousNote = note
        note.rules.append(rule)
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
        guard defersPersistence else { return true }
        guard hasUnsavedChanges else {
            acceptedDraftSuggestions.removeAll()
            return true
        }
        do {
            note = try store.saveChanges(from: baselineNote, to: note)
            let savedAcceptances = acceptedDraftSuggestions.filter { accepted in
                note.rules.contains { $0.contentKey == accepted.contentKey }
            }
            acceptedDraftSuggestions.removeAll()
            rules = note.rules
            SubtitleLearningPreferences.autoApplyWordCorrectionsAfterRecognition = autoApplyAfterRecognition
            baselineNote = note
            baselineAutoApplyAfterRecognition = autoApplyAfterRecognition
            hasUnsavedChanges = false
            if !savedAcceptances.isEmpty { dismissCurrent(savedAcceptances) }
            return true
        } catch {
            lastMessage = AppUIStrings.settingsWordCorrectionSaveFailedMessage
            return false
        }
    }

    func discard() {
        guard defersPersistence else { return }
        acceptedDraftSuggestions.removeAll()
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
        if defersPersistence {
            acceptedDraftSuggestions.append(rule)
            refreshSuggestions()
        } else {
            dismissSuggestionKey(rule)
        }
    }

    func dismissSuggestion(_ rule: WordCorrectionRule) {
        dismissSuggestionKey(rule)
    }

    func dismissAllSuggestions() {
        dismissCurrent(suggestions)
    }

    @discardableResult
    private func persist() -> Bool {
        if defersPersistence {
            rules = note.rules
            updateDraftState()
            return true
        }
        do {
            note = try store.saveChanges(from: baselineNote, to: note)
            baselineNote = note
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

    private func reloadStoredRules() {
        let latest = store.load()
        if defersPersistence, hasUnsavedChanges {
            let removed = Set(baselineNote.rules.map(\.contentKey)).subtracting(note.rules.map(\.contentKey))
            var additions = latest
            additions.rules.removeAll { removed.contains($0.contentKey) }
            note = note.merging(additions)
        } else {
            note = latest
            baselineNote = latest
        }
        rules = note.rules
        refreshSuggestions()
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
        dismissCurrent([rule])
    }

    private func dismissCurrent(_ rules: [WordCorrectionRule]) {
        suggestionRefreshTask?.cancel()
        let note = note
        let language = language
        let directory = directory
        suggestionRefreshTask = Task { @MainActor [weak self] in
            let suggestions = await CorrectionSuggestionPersistence.shared.dismissCurrent(
                rules,
                existingNote: note,
                language: language,
                directory: directory
            )
            guard !Task.isCancelled else { return }
            self?.suggestions = suggestions
        }
    }
}
