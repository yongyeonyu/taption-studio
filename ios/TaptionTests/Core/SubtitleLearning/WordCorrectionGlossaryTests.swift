import Foundation
import Testing
@testable import Taption

/// CMP-008: glossary import preview, export, round trip and merge ownership.
struct WordCorrectionGlossaryTests {
    private func data(_ text: String) -> Data { Data(text.utf8) }

    private func preview(
        _ text: String,
        against note: WordCorrectionNote = WordCorrectionNote(),
        scope: String? = nil
    ) throws -> WordCorrectionGlossary.Preview {
        try WordCorrectionGlossary.preview(data: data(text), against: note, defaultScope: scope)
    }

    private func pairs(_ rules: [WordCorrectionRule]) -> [String] {
        rules.map { "\($0.from)>\($0.to)@\($0.scopeLanguage ?? "*")" }
    }

    private func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("wc-glossary-\(UUID().uuidString)", isDirectory: true)
    }

    // MARK: Parsing and normalisation

    @Test func parsesCsvVariantsHeaderCommentsBomAndLineEndings() throws {
        let text = "\u{FEFF}From,To\r\n# a comment\r\n\r\n  teh , the \r\nrecieve,receive,kor\n\"dus\",\"does\"\ntab\tseparated\n"
        let result = try preview(text, scope: "en")
        #expect(pairs(result.accepted) == [
            "teh>the@eng", "recieve>receive@kor", "dus>does@eng", "tab>separated@eng"
        ])
        #expect(result.rejections.isEmpty && result.duplicates.isEmpty)
        #expect(result.lineCount == 4)
        #expect(result.accepted.allSatisfy { $0.match == .word && !$0.caseSensitive && $0.enabled })
    }

    @Test func normalisesDecomposedHangulAndTrimsWhitespace() throws {
        let decomposed = "하이퍼".decomposedStringWithCanonicalMapping
        let result = try preview("  \(decomposed) ,  하이퍼텍스트  \n")
        #expect(result.accepted.count == 1)
        #expect(result.accepted[0].from == "하이퍼")
        #expect(result.accepted[0].from.unicodeScalars.count == "하이퍼".unicodeScalars.count)
        #expect(result.accepted[0].to == "하이퍼텍스트")
    }

    @Test func utf16FileWithBomIsAccepted() throws {
        var payload = Data([0xFF, 0xFE])
        payload.append(try #require("teh,the\n".data(using: .utf16LittleEndian)))
        let result = try WordCorrectionGlossary.preview(data: payload, against: WordCorrectionNote(), defaultScope: nil)
        #expect(pairs(result.accepted) == ["teh>the@*"])
    }

    // MARK: Duplicates, rejections, legacy rules

    @Test func duplicatesAreReportedAgainstNoteAndWithinFile() throws {
        let note = WordCorrectionNote(rules: [WordCorrectionRule(from: "teh", to: "the")])
        let result = try preview("TEH,the\nnew,New\nnew,New\n", against: note)
        #expect(pairs(result.accepted) == ["new>New@*"])
        #expect(result.duplicates.map(\.lineNumber) == [1, 3])
        #expect(result.duplicates.map(\.isRepeatedInFile) == [false, true])
        #expect(result.rejections.isEmpty)
    }

    @Test func phraseSubstringAndOtherUnsupportedLinesAreRejectedNotApplied() throws {
        let text = """
        hello world,hi
        hi,hello world
        teh,the,contains
        teh,the,exact
        gone,
        same,same
        wild*,card
        onlyone
        a,b,c,d
        x,y,not a language
        """
        let result = try preview(text)
        #expect(result.accepted.isEmpty)
        #expect(result.rejections.map(\.reason) == [
            .phrase, .phrase, .substringRule, .substringRule, .emptyReplacement,
            .sameWord, .notSingleWord, .malformed, .malformed, .invalidLanguage
        ])
        #expect(result.rejections.map(\.lineNumber) == Array(1...10))
    }

    @Test func conflictsWithExistingRulesAreRejectedAndLegacyRulesSurvive() throws {
        let legacy = [
            WordCorrectionRule(from: "teh", to: "the", match: .contains),
            WordCorrectionRule(from: "whole phrase", to: "x", match: .exact),
            WordCorrectionRule(from: "keep", to: "kept", match: .word)
        ]
        let note = WordCorrectionNote(rules: legacy)
        let result = try preview("teh,THE\nthe,a\nkept,z\nfresh,Fresh\nkeep,kept\n", against: note)
        #expect(pairs(result.accepted) == ["fresh>Fresh@*"])
        // legacy contains rule: same source is a conflict, not a duplicate
        #expect(result.rejections.map(\.reason) == [.conflict, .conflict, .conflict])
        #expect(result.duplicates.map(\.lineNumber) == [5])
        #expect(note.rules == legacy, "Preview must not mutate or drop legacy rules")
    }

    @Test func conflictsInsideTheFileAreRejectedInOrder() throws {
        let result = try preview("a,b\na,c\nb,d\nd,a\nx,y\n")
        #expect(pairs(result.accepted) == ["a>b@*", "x>y@*"])
        #expect(result.rejections.map(\.reason) == [.conflict, .conflict, .conflict])
    }

    @Test func languageScopesIsolateConflicts() throws {
        let note = WordCorrectionNote(rules: [WordCorrectionRule(from: "chat", to: "talk", scopeLanguage: "eng")])
        let result = try preview("chat,Chat,fra\nchat,Cat,eng\nchat,Cat\n", against: note)
        #expect(pairs(result.accepted) == ["chat>Chat@fra"])
        #expect(result.rejections.count == 2)
    }

    // MARK: Bounds

    @Test func fileSizeLineCountAndEmptyFilesAreRefused() throws {
        let big = Data(repeating: 0x61, count: WordCorrectionGlossary.maximumFileBytes + 1)
        #expect(throws: WordCorrectionGlossary.ImportError.tooLarge) {
            try WordCorrectionGlossary.preview(data: big, against: WordCorrectionNote(), defaultScope: nil)
        }
        let manyLines = String(repeating: "\n", count: WordCorrectionGlossary.maximumLineCount + 5)
        #expect(throws: WordCorrectionGlossary.ImportError.tooManyLines) { try preview(manyLines) }
        #expect(throws: WordCorrectionGlossary.ImportError.noGlossaryLines) { try preview("# only\n\nfrom,to\n") }
        #expect(throws: WordCorrectionGlossary.ImportError.notText) {
            try WordCorrectionGlossary.preview(data: Data([0xC3, 0x28, 0xFF]), against: WordCorrectionNote(), defaultScope: nil)
        }
    }

    @Test func noteNeverGrowsPastTheRuleLimit() throws {
        let room = 3
        let existing = (0..<(WordCorrectionGlossary.maximumRuleCount - room)).map {
            WordCorrectionRule(from: "old\($0)x", to: "new\($0)y")
        }
        let lines = (0..<10).map { "imp\($0)x,Imp\($0)y" }.joined(separator: "\n")
        let result = try preview(lines, against: WordCorrectionNote(rules: existing))
        #expect(result.accepted.count == room)
        #expect(result.rejections.count == 7 && result.rejections.allSatisfy { $0.reason == .noteFull })
    }

    // MARK: Index equals WordCorrectionLearningPolicy.canAdd

    @Test func admissionIndexMatchesPolicyCanAddForGeneratedFiles() throws {
        let vocabulary = ["aa", "bb", "cc", "dd", "ee", "Aa", "BB"]
        let scopes: [String?] = [nil, "kor", "eng", "fra"]
        var seed: UInt64 = 0x9E3779B97F4A7C15
        func next(_ bound: Int) -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % UInt64(bound))
        }
        for _ in 0..<60 {
            var note = WordCorrectionNote()
            for _ in 0..<next(4) {
                note.rules.append(WordCorrectionRule(
                    from: vocabulary[next(vocabulary.count)], to: vocabulary[next(vocabulary.count)],
                    match: [.word, .contains, .exact][next(3)], scopeLanguage: scopes[next(scopes.count)]))
            }
            var lines: [(String, String, String?)] = []
            for _ in 0..<12 {
                lines.append((vocabulary[next(vocabulary.count)], vocabulary[next(vocabulary.count)],
                              scopes[next(scopes.count)]))
            }
            let text = lines.map { "\($0.0),\($0.1)" + ($0.2.map { ",\($0)" } ?? "") }.joined(separator: "\n")
            var expected: [String] = []
            var working = note
            for line in lines {
                let rule = WordCorrectionRule(from: line.0, to: line.1,
                                              scopeLanguage: WordCorrectionLearningPolicy.languageKey(line.2))
                if WordCorrectionLearningPolicy.canAdd(rule, to: working) {
                    working.rules.append(rule)
                    expected.append(pairs([rule])[0])
                }
            }
            let result = try preview(text, against: note)
            #expect(pairs(result.accepted) == expected)
        }
    }

    // MARK: Export and round trip

    @Test func exportWritesOnlyLosslessWordRulesInNoteOrder() {
        let note = WordCorrectionNote(rules: [
            WordCorrectionRule(from: "teh", to: "the"),
            WordCorrectionRule(from: "recieve", to: "receive", scopeLanguage: "kor"),
            WordCorrectionRule(from: "off", to: "On", enabled: false),
            WordCorrectionRule(from: "Case", to: "case", caseSensitive: true),
            WordCorrectionRule(from: "sub", to: "x", match: .contains),
            WordCorrectionRule(from: "two words", to: "x")
        ])
        let export = WordCorrectionGlossary.export(note)
        #expect(String(decoding: export.data, as: UTF8.self) == "teh,the\nrecieve,receive,kor\n")
        #expect(export.exportedCount == 2 && export.skippedCount == 4)
        #expect(WordCorrectionGlossary.export(WordCorrectionNote()).data.isEmpty)
    }

    @Test func exportThenImportIsIdentity() throws {
        let note = WordCorrectionNote(rules: [
            WordCorrectionRule(from: "from", to: "to"),
            WordCorrectionRule(from: "teh", to: "the"),
            WordCorrectionRule(from: "recieve", to: "receive", scopeLanguage: "kor"),
            WordCorrectionRule(from: "하이퍼", to: "하이퍼텍스트", scopeLanguage: "kor"),
            WordCorrectionRule(from: "O'Neil", to: "O’Neill"),
            WordCorrectionRule(from: "e-mail", to: "email", scopeLanguage: "eng")
        ])
        let export = WordCorrectionGlossary.export(note)
        // A rule literally named from->to must survive the header-row skip.
        #expect(String(decoding: export.data, as: UTF8.self).hasPrefix("\"from\",to\n"))
        let imported = try WordCorrectionGlossary.preview(data: export.data, against: WordCorrectionNote(), defaultScope: nil)
        #expect(imported.rejections.isEmpty && imported.duplicates.isEmpty)
        #expect(imported.accepted.map(\.contentKey) == note.rules.map(\.contentKey))
        #expect(imported.accepted.map(\.to) == note.rules.map(\.to))
        // second generation is byte-identical
        #expect(WordCorrectionGlossary.export(WordCorrectionNote(rules: imported.accepted)).data == export.data)
        // importing the export back into the same note changes nothing
        let again = try WordCorrectionGlossary.preview(data: export.data, against: note, defaultScope: nil)
        #expect(again.accepted.isEmpty && again.duplicates.count == note.rules.count)
    }

    // MARK: Prompt policy

    @Test func importedTermsStayInsideThePromptBudgetAndAreTrimmed() throws {
        let lines = (0..<120).map { "wrong\($0)x ,  Term\($0)Name  " }.joined(separator: "\n")
        let result = try preview(lines)
        #expect(result.accepted.count == 120)
        let note = WordCorrectionNote(rules: result.accepted)
        let terms = WhisperRecognitionVocabularyPromptPolicy.terms(from: note, language: nil)
        #expect(!terms.isEmpty && terms.count <= WhisperRecognitionVocabularyPromptPolicy.defaultMaximumTermCount)
        #expect(terms.allSatisfy { $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) && $0.hasPrefix("Term") })
        let prompt = try #require(WhisperRecognitionVocabularyPromptPolicy.prompt(from: note, language: nil))
        #expect(prompt.count <= WhisperRecognitionVocabularyPromptPolicy.characterBudget(forLanguage: nil))
        let korean = try preview((0..<60).map { "잘못\($0)번,올바른말\($0)번" }.joined(separator: "\n"), scope: "kor")
        let koreanPrompt = try #require(WhisperRecognitionVocabularyPromptPolicy.prompt(
            from: WordCorrectionNote(rules: korean.accepted), language: "kor"))
        #expect(koreanPrompt.count <= WhisperRecognitionVocabularyPromptPolicy.characterBudget(forLanguage: "kor"))
        let small = try preview("teh,the\nbrandname,BrandName\n")
        let smallTerms = WhisperRecognitionVocabularyPromptPolicy.terms(from: WordCorrectionNote(rules: small.accepted), language: nil)
        #expect(Set(smallTerms) == ["the", "BrandName"])
    }

    // MARK: Store concurrency

    @Test func glossaryMergeAndConcurrentRegistrationsDoNotLoseRules() throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WordCorrectionNoteStore(directory: directory)
        let baseline = store.load()
        let imported = try preview((0..<60).map { "imp\($0)x,Imp\($0)y" }.joined(separator: "\n"))
        var draft = baseline
        draft.rules.append(contentsOf: imported.accepted)
        var failures = 0
        let lock = NSLock()
        DispatchQueue.concurrentPerform(iterations: 61) { index in
            do {
                if index == 0 {
                    try store.saveChanges(from: baseline, to: draft)
                } else {
                    _ = try store.register(WordCorrectionRule(from: "bg\(index)x", to: "Bg\(index)y"))
                }
            } catch {
                lock.lock(); failures += 1; lock.unlock()
            }
        }
        let latest = store.load()
        #expect(failures == 0)
        #expect(latest.rules.count == 120)
        #expect(Set(latest.rules.map(\.contentKey)).count == 120)
    }
}

@MainActor
struct WordCorrectionGlossaryEditorTests {
    private func tempDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("wc-glossary-vm-\(UUID().uuidString)", isDirectory: true)
    }

    @Test func deferredImportStaysInTheDraftUntilParentSaveAndCancelDropsIt() throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        model.beginGlossaryImport(data: Data("teh,the\ndus,does\nhello world,hi\n".utf8))
        #expect(model.glossaryPreview?.accepted.count == 2)
        #expect(model.glossaryPreview?.rejections.map(\.reason) == [.phrase])
        #expect(model.rules.isEmpty && !model.hasUnsavedChanges, "A preview adds nothing")

        model.confirmGlossaryImport()
        #expect(model.glossaryPreview == nil)
        #expect(model.rules.map(\.from) == ["teh", "dus"])
        #expect(model.hasUnsavedChanges)
        #expect(model.glossaryStatus == .added(count: 2, savedImmediately: false))
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty, "Parent Save owns persistence")

        model.discard()
        #expect(model.rules.isEmpty && model.glossaryStatus == nil)
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.isEmpty)

        model.beginGlossaryImport(data: Data("teh,the\ndus,does\n".utf8))
        model.confirmGlossaryImport()
        #expect(model.commit())
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.map(\.from) == ["teh", "dus"])
        #expect(!model.hasUnsavedChanges)
    }

    @Test func cancellingPreviewAddsNothing() {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        model.beginGlossaryImport(data: Data("teh,the\n".utf8))
        model.cancelGlossaryImport()
        model.confirmGlossaryImport()
        #expect(model.rules.isEmpty && model.glossaryPreview == nil && !model.hasUnsavedChanges)
    }

    @Test func importSavedThroughTheStoreWhenTheParentDoesNotDefer() {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: false)
        model.beginGlossaryImport(data: Data("teh,the\n".utf8))
        model.confirmGlossaryImport()
        #expect(model.glossaryStatus == .added(count: 1, savedImmediately: true))
        #expect(WordCorrectionNoteStore(directory: directory).load().rules.map(\.to) == ["the"])
    }

    @Test func stalePreviewIsReplannedAgainstTheCurrentDraftAndStoredRegistrations() throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WordCorrectionNoteStore(directory: directory)
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        model.beginGlossaryImport(data: Data("teh,the\ndus,does\n".utf8))
        #expect(model.addRule(from: "teh", to: "the"))
        model.confirmGlossaryImport()
        #expect(model.glossaryStatus == .added(count: 1, savedImmediately: false))
        #expect(model.rules.map(\.from) == ["teh", "dus"])

        // A background registration made while Settings is open survives Save.
        #expect(try store.register(WordCorrectionRule(from: "bg", to: "Background")))
        #expect(model.commit())
        let saved = store.load().rules.map(\.from)
        #expect(Set(saved) == ["teh", "dus", "bg"])
    }

    @Test func conflictingRuleRegisteredBeforeSaveIsNotAdmittedByTheMerge() throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WordCorrectionNoteStore(directory: directory)
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        model.beginGlossaryImport(data: Data("dus,does\n".utf8))
        model.confirmGlossaryImport()
        #expect(try store.register(WordCorrectionRule(from: "dus", to: "dose")))
        #expect(model.commit())
        let rules = store.load().rules
        #expect(rules.count == 1 && rules[0].to == "dose", "Store admission rejects the later conflicting import")
    }

    @Test func exportReportsTheVisibleDraftAndEmptyNotesHaveNothingToExport() throws {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        #expect(model.makeGlossaryExport() == nil)
        #expect(model.glossaryStatus == .nothingToExport(skipped: 0))
        #expect(model.addRule(from: "teh", to: "the"))
        let export = try #require(model.makeGlossaryExport())
        #expect(String(decoding: export.data, as: UTF8.self) == "teh,the\n")
        model.finishGlossaryExport(export, succeeded: true)
        #expect(model.glossaryStatus == .exported(count: 1, skipped: 0))
    }

    @Test func importFailureLeavesTheNoteAndPreviewUntouched() {
        let directory = tempDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = WordCorrectionNoteEditorViewModel(directory: directory, defersPersistence: true)
        model.beginGlossaryImport(data: Data("# nothing\n".utf8))
        #expect(model.glossaryPreview == nil)
        #expect(model.glossaryStatus == .importFailed(.noGlossaryLines))
        #expect(model.rules.isEmpty)
    }
}
