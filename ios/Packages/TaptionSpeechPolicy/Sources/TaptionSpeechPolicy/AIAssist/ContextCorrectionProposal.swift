import Foundation

// AIASST1128 feature 1: STT misrecognition context correction.
// - `ContextCorrectionPrefilter` decides which cues are worth a cloud check
//   (credit guard: unchanged, already-checked and unsuspicious cues stay local).
// - `ContextCorrectionRequest`/`Response` pin the relay contract (schema v1).
// - `ContextCorrectionProposalValidator` turns untrusted model output into
//   underline suggestions bound to stable cue IDs and UTF-16 ranges (the
//   `NSRange` unit `SubtitleProofreadingWordCandidate` already uses).
// - `ContextCorrectionCandidateMerger` builds the 2-3 chip list the Pencil
//   tap / Scribble popover shows (PENCIL1128 5.1 source order).
// Nothing here edits subtitles; the proofreading owner applies a chosen
// candidate as one undo step.

public struct ContextCorrectionCue: Equatable, Sendable, Codable {
    public let id: UUID
    public let text: String

    public init(id: UUID, text: String) {
        self.id = id
        self.text = text
    }
}

public struct ContextCorrectionRequest: Equatable, Sendable, Codable {
    public static let schemaVersion = 1

    public let schemaVersion: Int
    public let requestID: String
    public let sourceRevision: Int
    public let language: String?
    public let glossary: [String]
    public let cues: [ContextCorrectionCue]

    public init(requestID: String, sourceRevision: Int, language: String?, glossary: [String], cues: [ContextCorrectionCue]) {
        self.schemaVersion = Self.schemaVersion
        self.requestID = requestID
        self.sourceRevision = sourceRevision
        self.language = language
        self.glossary = glossary
        self.cues = cues
    }

    public var inputCharacters: Int {
        cues.reduce(0) { $0 + $1.text.count } + glossary.reduce(0) { $0 + $1.count }
    }
}

public struct ContextCorrectionFinding: Equatable, Sendable, Codable {
    public let cueID: UUID
    public let utf16Start: Int
    public let utf16Length: Int
    public let original: String
    public let candidates: [String]
    public let reason: String?

    public init(cueID: UUID, utf16Start: Int, utf16Length: Int, original: String, candidates: [String], reason: String? = nil) {
        self.cueID = cueID
        self.utf16Start = utf16Start
        self.utf16Length = utf16Length
        self.original = original
        self.candidates = candidates
        self.reason = reason
    }
}

public struct ContextCorrectionResponse: Equatable, Sendable, Codable {
    public let schemaVersion: Int
    public let requestID: String
    public let sourceRevision: Int
    public let findings: [ContextCorrectionFinding]

    public init(schemaVersion: Int, requestID: String, sourceRevision: Int, findings: [ContextCorrectionFinding]) {
        self.schemaVersion = schemaVersion
        self.requestID = requestID
        self.sourceRevision = sourceRevision
        self.findings = findings
    }
}

// MARK: - Prefilter

public struct ContextCorrectionSelection: Equatable, Sendable {
    public let cues: [ContextCorrectionCue]
    public let skippedAlreadyChecked: Int
    public let skippedUnsuspicious: Int
    /// Cues left for a later request because this one reached its size limit.
    public let deferred: Int
}

public enum ContextCorrectionPrefilter {
    /// A cue is suspicious when it holds Latin letters or digits that are not
    /// glossary terms, or when the recognizer marked a low-confidence word.
    /// `forceAll` is for rows the user explicitly selected.
    public static func select(
        cues: [ContextCorrectionCue],
        lowConfidenceCueIDs: Set<UUID> = [],
        glossary: [String] = [],
        checkedFingerprints: Set<String> = [],
        maxCharacters: Int,
        forceAll: Bool = false
    ) -> ContextCorrectionSelection {
        let known = Set(glossary.map { $0.lowercased() })
        var picked: [ContextCorrectionCue] = []
        var characters = 0
        var alreadyChecked = 0
        var unsuspicious = 0
        var deferred = 0
        for cue in cues {
            let trimmed = cue.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if checkedFingerprints.contains(AIAssistCacheKey.cueFingerprint(cue.text)) {
                alreadyChecked += 1
                continue
            }
            guard forceAll || lowConfidenceCueIDs.contains(cue.id) || hasUnknownLatinOrDigits(cue.text, known: known) else {
                unsuspicious += 1
                continue
            }
            if characters + cue.text.count > maxCharacters {
                deferred += 1
                continue
            }
            characters += cue.text.count
            picked.append(cue)
        }
        return ContextCorrectionSelection(
            cues: picked,
            skippedAlreadyChecked: alreadyChecked,
            skippedUnsuspicious: unsuspicious,
            deferred: deferred
        )
    }

    static func hasUnknownLatinOrDigits(_ text: String, known: Set<String>) -> Bool {
        let separators = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)
        for token in text.components(separatedBy: separators) where !token.isEmpty {
            let hasLatinOrDigit = token.unicodeScalars.contains {
                ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0)
            }
            if hasLatinOrDigit, !known.contains(token.lowercased()) { return true }
        }
        return false
    }
}

// MARK: - Validator

public struct ContextCorrectionSuggestion: Equatable, Sendable {
    public let cueID: UUID
    public let utf16Start: Int
    public let utf16Length: Int
    public let original: String
    public let candidates: [String]
    public let reason: String?
}

public enum ContextCorrectionRejection: String, Equatable, Hashable, Sendable {
    case unknownCue = "unknown_cue"
    case rangeMismatch = "range_mismatch"
    case noCandidates = "no_candidates"
    case overlapping
}

public enum ContextCorrectionValidation: Equatable, Sendable {
    case accepted([ContextCorrectionSuggestion], rejected: [ContextCorrectionRejection: Int])
    /// The whole response is unusable: wrong schema/request, or the subtitles
    /// changed since the request (stale revision).
    case discarded(reason: String)
}

public enum ContextCorrectionProposalValidator {
    public static let maxCandidates = 3

    public static func validate(
        _ response: ContextCorrectionResponse,
        for request: ContextCorrectionRequest,
        currentRevision: Int
    ) -> ContextCorrectionValidation {
        guard response.schemaVersion == ContextCorrectionRequest.schemaVersion else {
            return .discarded(reason: "schema_version")
        }
        guard response.requestID == request.requestID else { return .discarded(reason: "request_id") }
        guard response.sourceRevision == request.sourceRevision, currentRevision == request.sourceRevision else {
            return .discarded(reason: "stale_revision")
        }
        let texts = Dictionary(request.cues.map { ($0.id, $0.text) }, uniquingKeysWith: { first, _ in first })
        var accepted: [ContextCorrectionSuggestion] = []
        var rejected: [ContextCorrectionRejection: Int] = [:]
        var taken: [UUID: [Range<Int>]] = [:]

        for finding in response.findings {
            guard let text = texts[finding.cueID] else {
                rejected[.unknownCue, default: 0] += 1
                continue
            }
            guard let range = locate(finding, in: text) else {
                rejected[.rangeMismatch, default: 0] += 1
                continue
            }
            let candidates = cleanCandidates(finding.candidates, original: finding.original)
            guard !candidates.isEmpty else {
                rejected[.noCandidates, default: 0] += 1
                continue
            }
            if (taken[finding.cueID] ?? []).contains(where: { $0.overlaps(range) }) {
                rejected[.overlapping, default: 0] += 1
                continue
            }
            taken[finding.cueID, default: []].append(range)
            accepted.append(ContextCorrectionSuggestion(
                cueID: finding.cueID,
                utf16Start: range.lowerBound,
                utf16Length: range.count,
                original: finding.original,
                candidates: candidates,
                reason: finding.reason
            ))
        }
        return .accepted(accepted, rejected: rejected)
    }

    /// Uses the stated range when it really holds `original`; otherwise
    /// relocates to the single occurrence of `original` (models are poor at
    /// offsets). Ambiguous or missing text is rejected.
    static func locate(_ finding: ContextCorrectionFinding, in text: String) -> Range<Int>? {
        let units = Array(text.utf16)
        let original = Array(finding.original.utf16)
        guard !original.isEmpty else { return nil }
        let stated = finding.utf16Start..<(finding.utf16Start + finding.utf16Length)
        if finding.utf16Start >= 0, finding.utf16Length == original.count, stated.upperBound <= units.count,
           Array(units[stated]) == original, isCharacterBoundary(stated, in: text) {
            return stated
        }
        var matches: [Range<Int>] = []
        if units.count >= original.count {
            for start in 0...(units.count - original.count) where Array(units[start..<(start + original.count)]) == original {
                matches.append(start..<(start + original.count))
                if matches.count > 1 { return nil }
            }
        }
        guard let match = matches.first, isCharacterBoundary(match, in: text) else { return nil }
        return match
    }

    static func isCharacterBoundary(_ range: Range<Int>, in text: String) -> Bool {
        let utf16 = text.utf16
        guard let lower = utf16.index(utf16.startIndex, offsetBy: range.lowerBound, limitedBy: utf16.endIndex),
              let upper = utf16.index(utf16.startIndex, offsetBy: range.upperBound, limitedBy: utf16.endIndex) else {
            return false
        }
        return lower.samePosition(in: text) != nil && upper.samePosition(in: text) != nil
    }

    static func cleanCandidates(_ raw: [String], original: String) -> [String] {
        let limit = original.count * 4 + 20
        var seen: Set<String> = [original]
        var out: [String] = []
        for candidate in raw {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmed.count <= limit,
                  trimmed.rangeOfCharacter(from: .newlines) == nil,
                  seen.insert(trimmed).inserted else { continue }
            out.append(trimmed)
            if out.count == maxCandidates { break }
        }
        return out
    }
}

// MARK: - Popover candidates

public enum ContextCorrectionCandidateMerger {
    /// Merges candidate lists in priority order (PENCIL1128 5.1: glossary,
    /// on-device proofreading, the user's own past corrections, then cloud
    /// context, then the raw Scribble text). Keeps order, drops duplicates and
    /// the original word.
    public static func merge(_ sources: [[String]], original: String, limit: Int = 3) -> [String] {
        var seen: Set<String> = [original]
        var out: [String] = []
        for source in sources {
            for candidate in source {
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
                out.append(trimmed)
                if out.count == limit { return out }
            }
        }
        return out
    }
}
