import Foundation
import CryptoKit

/// Optional app-owned asset. Imported or edited text is never a substitute for
/// the recognizer's original output. Copies retain the original observation IDs.
nonisolated struct WordCorrectionRecognitionBaseline: Codable, Equatable, Sendable {
    static let currentSchema = "taption.recognition_original_subtitles.v1"
    var schema = currentSchema
    let mediaIdentity: String
    let generationID: UUID
    let language: String?
    var fps: Double = 30
    let cues: [Cue]

    var isValid: Bool {
        schema == Self.currentSchema && !mediaIdentity.isEmpty && fps.isFinite && fps > 0
            && cues.count <= 100_000 && Set(cues.map(\.id)).count == cues.count
            && cues.allSatisfy { $0.startFrame >= 0 && $0.endFrame > $0.startFrame
                && !$0.observationID.isEmpty && $0.text.count <= 32_768 }
    }

    nonisolated struct Cue: Codable, Equatable, Sendable {
        let id: UUID
        let startFrame: Int
        let endFrame: Int
        let text: String
        let observationID: String
    }

    static func capture(_ segments: [SubtitleSegment], mediaIdentity: String,
                        generationID: UUID, language: String?, fps: Double = 30,
                        previous: Self? = nil) -> Self {
        let fps = FrameClockSync.normalizeFPS(fps)
        let oldCues = previous?.mediaIdentity == mediaIdentity && previous?.fps == fps
            ? (previous?.cues ?? []).sorted { $0.startFrame < $1.startFrame } : []
        func previousCue(start: Int, end: Int) -> Cue? {
            var lower = 0, upper = oldCues.count
            while lower < upper {
                let middle = lower + (upper - lower) / 2
                if oldCues[middle].startFrame < start { lower = middle + 1 }
                else { upper = middle }
            }
            return [lower - 1, lower].filter { oldCues.indices.contains($0) }.map { oldCues[$0] }
                .filter {
                    let intersection = max(0, min($0.endFrame, end) - max($0.startFrame, start))
                    return intersection > 0 && intersection * 2 >= min($0.endFrame - $0.startFrame, end - start)
                }.min {
                    abs($0.startFrame - start) + abs($0.endFrame - end)
                        < abs($1.startFrame - start) + abs($1.endFrame - end)
                }
        }
        let cues = segments.filter { !$0.isGap }.map { segment in
            let start = FrameClockSync.frame(for: segment.start, fps: fps, mode: .nearest)
            let end = FrameClockSync.frame(for: segment.end, fps: fps, mode: .nearest)
            let identity = "\(mediaIdentity)\u{1}\(fps)\u{1}\(start)\u{1}\(end)\u{1}\(segment.text)"
            let old = previousCue(start: start, end: end)
            return Cue(id: segment.id, startFrame: start,
                       endFrame: end, text: segment.text,
                       observationID: old?.observationID ?? SHA256.hash(data: Data(identity.utf8))
                        .map { String(format: "%02x", $0) }.joined())
        }
        return Self(mediaIdentity: mediaIdentity, generationID: generationID,
                    language: WordCorrectionLearningPolicy.languageKey(language), fps: fps, cues: cues)
    }
}

nonisolated enum WordCorrectionLearningPolicy {
    /// Apostrophes and hyphens are allowed only inside one word. Punctuation,
    /// deletion, phrases and Korean particle/stem expansion are not rules.
    private static let wordPattern = try! NSRegularExpression(
        pattern: #"^[\p{L}\p{M}\p{N}]+(?:['’\-][\p{L}\p{M}\p{N}]+)*$"#)

    static func isSingleWord(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return !text.isEmpty && text.count <= 100
            && wordPattern.firstMatch(in: text, range: range)?.range == range
    }

    static func languageKey(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        let prefix = value.lowercased().replacingOccurrences(of: "_", with: "-")
            .split(separator: "-").first.map(String.init) ?? value.lowercased()
        switch prefix {
        case "auto", "automatic", "und", "zxx": return nil
        case "en", "eng": return "eng"
        case "ko", "kor": return "kor"
        default: return prefix
        }
    }

    static func eligible(_ rule: WordCorrectionRule) -> Bool {
        rule.match == .word && isSingleWord(rule.from) && isSingleWord(rule.to)
            && rule.from != rule.to
    }

    static func wordOnly(_ note: WordCorrectionNote) -> WordCorrectionNote {
        var result = note
        result.rules = note.rules.filter(eligible)
        return result
    }

    /// Conflicting sources and replacement chains can silently undo a user's
    /// intent. Keep them manual rather than automatically choosing a winner.
    static func canAdd(_ rule: WordCorrectionRule, to note: WordCorrectionNote) -> Bool {
        guard eligible(rule) else { return false }
        let key = languageKey(rule.scopeLanguage)
        return !note.rules.contains { existing in
            let scope = languageKey(existing.scopeLanguage)
            guard scope == nil || key == nil || scope == key else { return false }
            let from = existing.from.lowercased(), to = existing.to.lowercased()
            return from == rule.from.lowercased()
                || from == rule.to.lowercased() || to == rule.from.lowercased()
        }
    }

    /// Bounded word alignment. A hunk must be exactly one replacement. Insert,
    /// delete and adjacent multiword rewrites are declined, not zipped by index.
    static func substitutions(before: String, after: String) -> [(from: String, to: String)] {
        func words(_ text: String) -> [String] {
            text.split(whereSeparator: \.isWhitespace).map {
                String($0).trimmingCharacters(in: .punctuationCharacters.union(.symbols))
            }
        }
        let lhs = words(before), rhs = words(after)
        guard !lhs.isEmpty, lhs.count <= 128, rhs.count <= 128 else { return [] }
        var distances = Array(repeating: Array(repeating: 0, count: rhs.count + 1), count: lhs.count + 1)
        for i in 0...lhs.count { distances[i][0] = i }
        for j in 0...rhs.count { distances[0][j] = j }
        for i in 1...lhs.count {
            guard !rhs.isEmpty else { return [] }
            for j in 1...rhs.count {
                distances[i][j] = min(distances[i - 1][j] + 1,
                                     distances[i][j - 1] + 1,
                                     distances[i - 1][j - 1] + (lhs[i - 1] == rhs[j - 1] ? 0 : 1))
            }
        }
        var i = lhs.count, j = rhs.count
        var operations: [(String?, String?)] = []
        while i > 0 || j > 0 {
            if i > 0, j > 0,
               distances[i][j] == distances[i - 1][j - 1] + (lhs[i - 1] == rhs[j - 1] ? 0 : 1) {
                operations.append((lhs[i - 1], rhs[j - 1])); i -= 1; j -= 1
            } else if i > 0, distances[i][j] == distances[i - 1][j] + 1 {
                operations.append((lhs[i - 1], nil)); i -= 1
            } else {
                operations.append((nil, rhs[j - 1])); j -= 1
            }
        }
        var result: [(from: String, to: String)] = []
        var hunk: [(String?, String?)] = []
        func appendHunk() {
            if hunk.count == 1, let from = hunk[0].0, let to = hunk[0].1,
               isSingleWord(from), isSingleWord(to), from != to {
                result.append((from, to))
            }
            hunk.removeAll(keepingCapacity: true)
        }
        for operation in operations.reversed() {
            if let a = operation.0, let b = operation.1, a == b { appendHunk() }
            else { hunk.append(operation) }
        }
        appendHunk()
        return result
    }
}

nonisolated struct WordCorrectionLearningObservation: Sendable {
    let before: String
    let after: String
    let cueIdentity: String
    let language: String?
}

nonisolated struct WordCorrectionLearningCandidate: Sendable {
    let rule: WordCorrectionRule
    let context: String
    let revision: Int
}
