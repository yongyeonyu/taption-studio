import Foundation

/// Explicit, user-invoked glossary exchange for the word correction note
/// (`CMP-008`). Pure value logic: it parses a CSV/TXT `wrong,preferred[,language]`
/// file into a PREVIEW against a note and renders a note back to the same
/// format. It never reads or writes the note store; callers merge accepted rules
/// through the parent Save/Cancel-owned draft, which reaches
/// `WordCorrectionNoteStore.saveChanges(from:to:)` (the concurrent mutation API).
///
/// Imported rules are manual whole-word rules: `match == .word`, no learning
/// evidence, no phrase, no substring and no deletion rules (`COR004F310`). Every
/// admission decision is `WordCorrectionLearningPolicy.canAdd`, evaluated through
/// an index so a large file stays linear instead of quadratic.
nonisolated enum WordCorrectionGlossary {
    /// Larger files are refused before parsing.
    static let maximumFileBytes = 256 * 1024
    /// Files with more physical lines are refused as a whole.
    static let maximumLineCount = 5_000
    /// Import never grows a note beyond this many rules.
    static let maximumRuleCount = 1_000
    static let fileName = "finalier-glossary.csv"

    nonisolated enum RejectionReason: String, Equatable, Sendable, CaseIterable {
        case malformed
        case emptyReplacement
        case phrase
        case notSingleWord
        case sameWord
        case substringRule
        case invalidLanguage
        case conflict
        case noteFull
    }

    nonisolated enum ImportError: Error, Equatable, Sendable {
        case notText
        case tooLarge
        case tooManyLines
        case noGlossaryLines
        case unreadable
    }

    nonisolated struct Rejection: Equatable, Sendable {
        let lineNumber: Int
        let text: String
        let reason: RejectionReason
    }

    nonisolated struct Duplicate: Equatable, Sendable {
        let lineNumber: Int
        let from: String
        let to: String
        /// True when an earlier line of the same file already supplied the rule.
        let isRepeatedInFile: Bool
    }

    nonisolated struct Preview: Equatable, Sendable {
        let accepted: [WordCorrectionRule]
        let duplicates: [Duplicate]
        let rejections: [Rejection]
        /// Glossary lines examined (blank, comment and header lines excluded).
        let lineCount: Int

        var isEmpty: Bool { accepted.isEmpty && duplicates.isEmpty && rejections.isEmpty }
    }

    nonisolated struct Export: Equatable, Sendable {
        let data: Data
        let exportedCount: Int
        /// Rules that cannot be represented as a plain `from,to` line without
        /// changing meaning: disabled, case-sensitive, phrase or partial-word.
        let skippedCount: Int
    }

    // MARK: - Import

    /// Parses `data` and classifies every line against `note` without mutating it.
    /// `defaultScope` is applied to lines with no language column (the editor's
    /// language, matching manual rule entry).
    static func preview(
        data: Data,
        against note: WordCorrectionNote,
        defaultScope: String?
    ) throws -> Preview {
        guard data.count <= maximumFileBytes else { throw ImportError.tooLarge }
        let text = try decode(data)
        let rows = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
        guard rows.count <= maximumLineCount + 1 else { throw ImportError.tooManyLines }

        var index = AdmissionIndex(note: note)
        var accepted: [WordCorrectionRule] = []
        var duplicates: [Duplicate] = []
        var rejections: [Rejection] = []
        var lineCount = 0
        var sawContent = false
        let fallbackScope = WordCorrectionLearningPolicy.languageKey(defaultScope)

        for (offset, substring) in rows.enumerated() {
            let number = offset + 1
            let raw = String(substring).trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.isEmpty || raw.hasPrefix("#") { continue }
            if !sawContent {
                sawContent = true
                let lowered = raw.lowercased()
                if lowered == "from,to" || lowered == "from,to,language" { continue }
            }
            lineCount += 1

            let fields = splitFields(raw)
            guard (2...3).contains(fields.count), !fields[0].isEmpty else {
                rejections.append(Rejection(lineNumber: number, text: display(raw), reason: .malformed))
                continue
            }
            let from = fields[0].precomposedStringWithCanonicalMapping
            let to = fields[1].precomposedStringWithCanonicalMapping
            var scope = fallbackScope
            if fields.count == 3, !fields[2].isEmpty {
                switch scopeColumn(fields[2]) {
                case .scope(let value): scope = value
                case .substring:
                    rejections.append(Rejection(lineNumber: number, text: display(raw), reason: .substringRule))
                    continue
                case .invalid:
                    rejections.append(Rejection(lineNumber: number, text: display(raw), reason: .invalidLanguage))
                    continue
                }
            }
            if to.isEmpty {
                rejections.append(Rejection(lineNumber: number, text: display(raw), reason: .emptyReplacement))
                continue
            }
            let rule = WordCorrectionRule(from: from, to: to, match: .word,
                                          caseSensitive: false, scopeLanguage: scope)
            if let reason = structuralRejection(rule) {
                rejections.append(Rejection(lineNumber: number, text: display(raw), reason: reason))
                continue
            }
            switch index.classify(rule, acceptedCount: accepted.count) {
            case .duplicate(let repeated):
                duplicates.append(Duplicate(lineNumber: number, from: from, to: to,
                                            isRepeatedInFile: repeated))
            case .conflict:
                rejections.append(Rejection(lineNumber: number, text: display(raw), reason: .conflict))
            case .noteFull:
                rejections.append(Rejection(lineNumber: number, text: display(raw), reason: .noteFull))
            case .accept:
                index.insert(rule, fromFile: true)
                accepted.append(rule)
            }
        }
        guard lineCount > 0 else { throw ImportError.noGlossaryLines }
        return Preview(accepted: accepted, duplicates: duplicates,
                       rejections: rejections, lineCount: lineCount)
    }

    private static func structuralRejection(_ rule: WordCorrectionRule) -> RejectionReason? {
        if rule.from.contains(where: \.isWhitespace) || rule.to.contains(where: \.isWhitespace) {
            return .phrase
        }
        guard WordCorrectionLearningPolicy.isSingleWord(rule.from),
              WordCorrectionLearningPolicy.isSingleWord(rule.to) else { return .notSingleWord }
        guard rule.from != rule.to else { return .sameWord }
        return nil
    }

    private nonisolated enum ScopeColumn { case scope(String?), substring, invalid }

    private static func scopeColumn(_ value: String) -> ScopeColumn {
        let lowered = value.lowercased()
        if ["contains", "exact", "substring", "partial"].contains(lowered) { return .substring }
        if lowered == "word" { return .scope(nil) }
        let isLanguageTag = value.range(of: #"^[A-Za-z]{2,3}([-_][A-Za-z0-9]{1,8})*$"#,
                                        options: .regularExpression) != nil
        return isLanguageTag ? .scope(WordCorrectionLearningPolicy.languageKey(value)) : .invalid
    }

    private static func decode(_ data: Data) throws -> String {
        if data.starts(with: [0xFF, 0xFE]) || data.starts(with: [0xFE, 0xFF]) {
            if let text = String(data: data, encoding: .utf16) { return text }
            throw ImportError.notText
        }
        var bytes = data
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes = bytes.dropFirst(3) }
        guard let text = String(data: bytes, encoding: .utf8) else { throw ImportError.notText }
        return text
    }

    /// Minimal RFC 4180 field splitter (quoted fields, doubled quotes). A line
    /// without a comma falls back to tab, which spreadsheets produce for TSV.
    private static func splitFields(_ line: String) -> [String] {
        let separator: Character = line.contains(",") || !line.contains("\t") ? "," : "\t"
        var fields: [String] = []
        var current = ""
        var inQuotes = false
        var iterator = line.makeIterator()
        var pending: Character? = iterator.next()
        while let character = pending {
            pending = iterator.next()
            if inQuotes {
                if character == "\"" {
                    if pending == "\"" { current.append("\""); pending = iterator.next() }
                    else { inQuotes = false }
                } else {
                    current.append(character)
                }
            } else if character == "\"" && current.trimmingCharacters(in: .whitespaces).isEmpty {
                current = ""
                inQuotes = true
            } else if character == separator {
                fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            } else {
                current.append(character)
            }
        }
        fields.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return fields
    }

    private static func display(_ raw: String) -> String {
        raw.count > 80 ? String(raw.prefix(80)) + "…" : raw
    }

    // MARK: - Export

    /// Renders the whole-word rules of `note` as `from,to[,language]` lines in note
    /// order. Importing the result into an empty note reproduces exactly these
    /// rules (content identity: from, to, language scope, whole-word, enabled).
    static func export(_ note: WordCorrectionNote) -> Export {
        var lines: [String] = []
        var skipped = 0
        for rule in note.rules {
            guard WordCorrectionLearningPolicy.eligible(rule), rule.enabled, !rule.caseSensitive else {
                skipped += 1
                continue
            }
            var fields = [rule.from, rule.to]
            if let scope = WordCorrectionLearningPolicy.languageKey(rule.scopeLanguage) {
                fields.append(scope)
            }
            lines.append(fields.joined(separator: ","))
        }
        // A first line that reads as the header row would be skipped on import;
        // quoting its first field keeps the round trip exact.
        if let first = lines.first, ["from,to", "from,to,language"].contains(first.lowercased()) {
            let comma = first.firstIndex(of: ",")!
            lines[0] = "\"\(first[..<comma])\"\(first[comma...])"
        }
        let text = lines.isEmpty ? "" : lines.joined(separator: "\n") + "\n"
        return Export(data: Data(text.utf8), exportedCount: lines.count, skippedCount: skipped)
    }

    // MARK: - Admission index

    /// `WordCorrectionLearningPolicy.canAdd` semantics over hashed lookups: a rule
    /// conflicts with an existing one in an overlapping language scope when its
    /// source equals that rule's source, or the sources/targets chain.
    private nonisolated struct AdmissionIndex {
        private static let anyScope = "*"
        private var fromByScope: [String: Set<String>] = [:]
        private var toByScope: [String: Set<String>] = [:]
        private var wordTargets: [String: Set<String>] = [:]
        private var fileKeys: Set<String> = []
        private let ruleCount: Int

        init(note: WordCorrectionNote) {
            ruleCount = note.rules.count
            for rule in note.rules { insert(rule, fromFile: false) }
        }

        nonisolated enum Decision { case accept, duplicate(repeatedInFile: Bool), conflict, noteFull }

        func classify(_ rule: WordCorrectionRule, acceptedCount: Int) -> Decision {
            let scope = Self.scopeKey(rule)
            let from = rule.from.lowercased()
            let duplicateKey = "\(scope)\u{1}\(from)"
            if wordTargets[duplicateKey]?.contains(rule.to) == true {
                return .duplicate(repeatedInFile: fileKeys.contains(duplicateKey + "\u{1}" + rule.to))
            }
            let to = rule.to.lowercased()
            let scopes: [String] = scope == Self.anyScope
                ? Array(Set(fromByScope.keys).union(toByScope.keys))
                : [scope, Self.anyScope]
            for candidate in scopes {
                if let sources = fromByScope[candidate], sources.contains(from) || sources.contains(to) {
                    return .conflict
                }
                if let targets = toByScope[candidate], targets.contains(from) { return .conflict }
            }
            if ruleCount + acceptedCount >= WordCorrectionGlossary.maximumRuleCount { return .noteFull }
            return .accept
        }

        mutating func insert(_ rule: WordCorrectionRule, fromFile: Bool) {
            let scope = Self.scopeKey(rule)
            let from = rule.from.lowercased()
            fromByScope[scope, default: []].insert(from)
            toByScope[scope, default: []].insert(rule.to.lowercased())
            if rule.match == .word {
                let key = "\(scope)\u{1}\(from)"
                wordTargets[key, default: []].insert(rule.to)
                if fromFile { fileKeys.insert(key + "\u{1}" + rule.to) }
            }
        }

        private static func scopeKey(_ rule: WordCorrectionRule) -> String {
            WordCorrectionLearningPolicy.languageKey(rule.scopeLanguage) ?? anyScope
        }
    }
}
