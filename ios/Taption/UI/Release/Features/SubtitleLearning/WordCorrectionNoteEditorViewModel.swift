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
    /// Glossary file waiting for the user's Add/Cancel decision (`CMP-008`).
    @Published private(set) var glossaryPreview: WordCorrectionGlossary.Preview?
    @Published private(set) var glossaryStatus: GlossaryStatus?

    /// Outcome of the last glossary action, rendered by the view.
    enum GlossaryStatus: Equatable {
        case added(count: Int, savedImmediately: Bool)
        case importFailed(WordCorrectionGlossary.ImportError)
        case exported(count: Int, skipped: Int)
        case nothingToExport(skipped: Int)
        case exportFailed
    }

    private let store: WordCorrectionNoteStore
    private let directory: URL
    private let language: String?
    private let defersPersistence: Bool
    private var note: WordCorrectionNote
    private var baselineNote: WordCorrectionNote
    private var baselineAutoApplyAfterRecognition: Bool
    private var acceptedDraftSuggestions: [WordCorrectionRule] = []
    private var pendingGlossaryData: Data?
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
            clearGlossaryDraftState()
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
        clearGlossaryDraftState()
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

    // MARK: - Glossary import / export (CMP-008)

    /// Reads a user-picked CSV/TXT file and shows a preview. Nothing is added yet.
    func beginGlossaryImport(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: WordCorrectionGlossary.maximumFileBytes + 1) ?? Data()
            beginGlossaryImport(data: data)
        } catch {
            failGlossaryImport(.unreadable)
        }
    }

    func beginGlossaryImport(data: Data) {
        do {
            let preview = try WordCorrectionGlossary.preview(data: data, against: note, defaultScope: language)
            pendingGlossaryData = data
            glossaryPreview = preview
            glossaryStatus = nil
        } catch let error as WordCorrectionGlossary.ImportError {
            failGlossaryImport(error)
        } catch {
            failGlossaryImport(.unreadable)
        }
    }

    func failGlossaryImport(_ error: WordCorrectionGlossary.ImportError) {
        pendingGlossaryData = nil
        glossaryPreview = nil
        glossaryStatus = .importFailed(error)
    }

    func cancelGlossaryImport() {
        pendingGlossaryData = nil
        glossaryPreview = nil
    }

    /// Adds the previewed rules through the same path as a manual add: the draft
    /// when the parent owns Save/Cancel, otherwise `WordCorrectionNoteStore.saveChanges`
    /// (which re-admits each rule against the latest stored note). The file is
    /// planned again against the current note first, so rules that became
    /// duplicates or conflicts since the preview are not added.
    func confirmGlossaryImport() {
        guard let data = pendingGlossaryData else { return }
        pendingGlossaryData = nil
        glossaryPreview = nil
        guard let fresh = try? WordCorrectionGlossary.preview(data: data, against: note, defaultScope: language),
              !fresh.accepted.isEmpty else {
            glossaryStatus = .added(count: 0, savedImmediately: !defersPersistence)
            return
        }
        let previousNote = note
        note.rules.append(contentsOf: fresh.accepted)
        guard persist() else {
            note = previousNote
            return
        }
        let keys = Set(note.rules.map(\.contentKey))
        let added = fresh.accepted.filter { keys.contains($0.contentKey) }.count
        glossaryStatus = .added(count: added, savedImmediately: !defersPersistence)
    }

    /// Adds glossary lines the user already reviewed elsewhere (the external AI
    /// glossary checklist, ADR `BYOA1213P3`) through the same admission and
    /// draft/save path as a confirmed file import. Returns how many rules were
    /// added; duplicates and conflicts with the current note add nothing.
    @discardableResult
    func addReviewedGlossary(data: Data) -> Int {
        pendingGlossaryData = data
        glossaryStatus = nil
        confirmGlossaryImport()
        guard case .added(let count, _) = glossaryStatus else { return 0 }
        return count
    }

    /// Lowercased sources and targets of the visible note (draft included).
    var knownGlossaryWords: Set<String> {
        Set(note.rules.flatMap { [$0.from.lowercased(), $0.to.lowercased()] })
    }

    /// The visible note (draft included) as a CSV glossary. The view presents the
    /// file exporter and reports the outcome through `finishGlossaryExport`.
    func makeGlossaryExport() -> WordCorrectionGlossary.Export? {
        let export = WordCorrectionGlossary.export(note)
        guard export.exportedCount > 0 else {
            glossaryStatus = .nothingToExport(skipped: export.skippedCount)
            return nil
        }
        return export
    }

    func finishGlossaryExport(_ export: WordCorrectionGlossary.Export, succeeded: Bool) {
        glossaryStatus = succeeded
            ? .exported(count: export.exportedCount, skipped: export.skippedCount)
            : .exportFailed
    }

    func dismissGlossaryStatus() {
        glossaryStatus = nil
    }

    private func clearGlossaryDraftState() {
        pendingGlossaryData = nil
        glossaryPreview = nil
        glossaryStatus = nil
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

extension WordCorrectionNoteEditorViewModel {
    /// Key paths of every `@Published` property, built at launch by
    /// `PublishedKeyPathPrewarm` (generated, REL1116ALL).
    static func publishedKeyPathsForPrewarm() -> [AnyKeyPath] {
        [
            \WordCorrectionNoteEditorViewModel.rules,
            \WordCorrectionNoteEditorViewModel._rules,
            \WordCorrectionNoteEditorViewModel.suggestions,
            \WordCorrectionNoteEditorViewModel._suggestions,
            \WordCorrectionNoteEditorViewModel.autoApplyAfterRecognition,
            \WordCorrectionNoteEditorViewModel._autoApplyAfterRecognition,
            \WordCorrectionNoteEditorViewModel.lastMessage,
            \WordCorrectionNoteEditorViewModel._lastMessage,
            \WordCorrectionNoteEditorViewModel.hasUnsavedChanges,
            \WordCorrectionNoteEditorViewModel._hasUnsavedChanges,
            \WordCorrectionNoteEditorViewModel.glossaryPreview,
            \WordCorrectionNoteEditorViewModel._glossaryPreview,
            \WordCorrectionNoteEditorViewModel.glossaryStatus,
            \WordCorrectionNoteEditorViewModel._glossaryStatus
        ]
    }
}
