import Foundation

/// Hard exclusions for edit pairs (PERS1201A01 section 4.3).
///
/// A pair that fails one of these rules never reaches a training split. The
/// rules are pure and use only the pair's own text and edit metadata. The Mac
/// trainer (`tools/subtitle_learning_trainer/noise_filter.py`) gives the same
/// verdict for the same row: the order of the checks, the thresholds and the
/// reason strings are one contract, pinned by `noise_filter_parity_v1.json`.
///
/// Not decided here: "proper noun only" needs a tagger, so the caller that
/// writes a pair records `rejectReason` and this filter honours it; repeated-
/// edit promotion (4.4) belongs to the app's correction accumulator.
public nonisolated enum SubtitleLearningNoiseFilter {
    public static let schema = "taption.subtitle_learning_noise_filter.v1"
    public static let maximumEditRatio = 0.6
    public static let maximumEditCount = 20
    public static let maximumSessionSeconds: Double = 30 * 60
    public static let minimumAverageLogProbability = -1.0
    public static let maximumMetricScalars = 2_000
    public static let minimumForeignLetters = 4

    public struct Reason: RawRepresentable, Hashable, Codable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let reviewRejected = Reason(rawValue: "review_rejected")
        public static let weakGroundTruth = Reason(rawValue: "weak_ground_truth")
        public static let invalidEditMetadata = Reason(rawValue: "invalid_edit_metadata")
        public static let duplicatePair = Reason(rawValue: "duplicate_pair")
        public static let pairTooLong = Reason(rawValue: "pair_too_long")
        public static let reverted = Reason(rawValue: "reverted")
        public static let noEdit = Reason(rawValue: "no_edit")
        public static let rewrite = Reason(rawValue: "rewrite")
        public static let mixedSession = Reason(rawValue: "mixed_session")
        public static let lowConfidence = Reason(rawValue: "low_confidence")
        public static let languageMismatch = Reason(rawValue: "language_mismatch")
        public static let numericSymbolOneOff = Reason(rawValue: "numeric_symbol_one_off")

        /// Excluded from adapter training but kept as a personal-dictionary
        /// candidate.
        public var isDictionaryCandidate: Bool { self == .numericSymbolOneOff }
    }

    public enum ReviewState: String, Codable, Sendable {
        case reviewed, weak, rejected
    }

    /// What the filter reads from one pair.
    public struct Evidence: Equatable, Sendable {
        public var pairID: UUID?
        public var rawText: String
        public var targetText: String
        public var editCount: Int
        public var undoCount: Int
        public var reverted: Bool
        public var reviewState: ReviewState
        public var sttEngine: String?
        public var averageLogProbability: Double?
        public var editSessionSeconds: Double?
        public var rejectReason: String?

        public init(
            pairID: UUID? = nil,
            rawText: String,
            targetText: String,
            editCount: Int = 0,
            undoCount: Int = 0,
            reverted: Bool = false,
            reviewState: ReviewState = .reviewed,
            sttEngine: String? = nil,
            averageLogProbability: Double? = nil,
            editSessionSeconds: Double? = nil,
            rejectReason: String? = nil
        ) {
            self.pairID = pairID
            self.rawText = rawText
            self.targetText = targetText
            self.editCount = editCount
            self.undoCount = undoCount
            self.reverted = reverted
            self.reviewState = reviewState
            self.sttEngine = sttEngine
            self.averageLogProbability = averageLogProbability
            self.editSessionSeconds = editSessionSeconds
            self.rejectReason = rejectReason
        }
    }

    /// One verdict per pair, in order, judged as one dataset: a repeated pair
    /// and a digits-only change seen once depend on the other rows.
    public static func verdicts(language: String, pairs: [Evidence]) -> [Reason?] {
        var keyCounts: [NumericSymbolKey: Int] = [:]
        for pair in pairs {
            if let key = numericSymbolKey(language: language, rawText: pair.rawText, targetText: pair.targetText) {
                keyCounts[key, default: 0] += 1
            }
        }
        var seen = Set<UUID>()
        return pairs.map { verdict(for: $0, language: language, seenPairIDs: &seen, numericKeyCounts: keyCounts) }
    }

    static func verdict(
        for pair: Evidence,
        language: String,
        seenPairIDs: inout Set<UUID>,
        numericKeyCounts: [NumericSymbolKey: Int]
    ) -> Reason? {
        if let preset = pair.rejectReason?.trimmingCharacters(in: .whitespacesAndNewlines), !preset.isEmpty {
            return Reason(rawValue: preset)
        }
        switch pair.reviewState {
        case .rejected: return .reviewRejected
        case .weak: return .weakGroundTruth
        case .reviewed: break
        }
        guard pair.editCount >= 0, pair.undoCount >= 0,
              pair.editSessionSeconds.map({ !$0.isNaN && $0 >= 0 }) ?? true,
              pair.averageLogProbability.map({ !$0.isNaN }) ?? true else {
            return .invalidEditMetadata
        }
        if let pairID = pair.pairID, !seenPairIDs.insert(pairID).inserted {
            return .duplicatePair
        }
        let raw = normalizedScalars(pair.rawText)
        let target = normalizedScalars(pair.targetText)
        if max(raw.count, target.count) > maximumMetricScalars { return .pairTooLong }
        if pair.undoCount > 0, pair.reverted { return .reverted }
        let distance = editDistance(raw, target)
        if distance == 0 { return .noEdit }
        if Double(distance) / Double(max(raw.count, target.count)) > maximumEditRatio { return .rewrite }
        if pair.editCount > maximumEditCount
            || (pair.editSessionSeconds.map { $0 > maximumSessionSeconds } ?? false) {
            return .mixedSession
        }
        let engine = (pair.sttEngine ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let logProbability = pair.averageLogProbability,
           engine != "deepgram",
           logProbability < minimumAverageLogProbability {
            return .lowConfidence
        }
        if languageMismatch(language: language, text: pair.targetText) { return .languageMismatch }
        if let key = numericSymbolKey(language: language, rawText: pair.rawText, targetText: pair.targetText),
           numericKeyCounts[key, default: 0] <= 1 {
            return .numericSymbolOneOff
        }
        return nil
    }

    // MARK: Text

    /// NFC, whitespace runs collapsed to one space, ends trimmed.
    public static func normalizedText(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        result.append(contentsOf: normalizedScalars(text))
        return String(result)
    }

    static func normalizedScalars(_ text: String) -> [Unicode.Scalar] {
        var result: [Unicode.Scalar] = []
        var pendingSpace = false
        for scalar in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            if isSpace(scalar) {
                pendingSpace = !result.isEmpty
            } else {
                if pendingSpace { result.append(" ") }
                pendingSpace = false
                result.append(scalar)
            }
        }
        return result
    }

    /// (Levenshtein distance over Unicode scalars, distance / longer length)
    /// of the normalized texts.
    public static func editMetrics(rawText: String, targetText: String) -> (distance: Int, ratio: Double) {
        let raw = normalizedScalars(rawText)
        let target = normalizedScalars(targetText)
        let longest = max(raw.count, target.count)
        guard longest > 0 else { return (0, 0) }
        let distance = editDistance(raw, target)
        return (distance, Double(distance) / Double(longest))
    }

    static func editDistance(_ left: [Unicode.Scalar], _ right: [Unicode.Scalar]) -> Int {
        if left == right { return 0 }
        let (long, short) = left.count >= right.count ? (left, right) : (right, left)
        var previous = Array(0 ... short.count)
        var current = [Int](repeating: 0, count: short.count + 1)
        for (row, longScalar) in long.enumerated() {
            current[0] = row + 1
            for (column, shortScalar) in short.enumerated() {
                current[column + 1] = min(
                    previous[column + 1] + 1,
                    current[column] + 1,
                    previous[column] + (longScalar == shortScalar ? 0 : 1)
                )
            }
            swap(&previous, &current)
        }
        return previous[short.count]
    }

    /// True when the text has letters and none of them is in the language's
    /// script. A Korean line with an English brand name passes; a language
    /// without a known script is never judged.
    public static func languageMismatch(language: String, text: String) -> Bool {
        let key = language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .split(separator: "-", omittingEmptySubsequences: false).first.map(String.init) ?? ""
        guard let expected = scriptByLanguage[key] else { return false }
        let letters = normalizedScalars(text).filter(isLetter)
        if letters.contains(where: { script(of: $0) == expected }) { return false }
        return letters.count >= minimumForeignLetters
    }

    struct NumericSymbolKey: Hashable {
        let language: String
        let raw: String
        let target: String
    }

    /// The substitution key when only digits or symbols changed, else nil.
    static func numericSymbolKey(language: String, rawText: String, targetText: String) -> NumericSymbolKey? {
        let raw = normalizedScalars(rawText)
        let target = normalizedScalars(targetText)
        guard raw != target, raw.filter(isLetter) == target.filter(isLetter) else { return nil }
        func marks(_ scalars: [Unicode.Scalar]) -> String {
            var view = String.UnicodeScalarView()
            view.append(contentsOf: scalars.filter { !isLetter($0) && !isSpace($0) })
            return String(view)
        }
        let rawMarks = marks(raw)
        let targetMarks = marks(target)
        // Same letters and same marks: only spacing changed (띄어쓰기), which
        // is an ordinary correction, not a digits-or-symbols substitution.
        guard rawMarks != targetMarks else { return nil }
        return NumericSymbolKey(
            language: language.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            raw: rawMarks,
            target: targetMarks
        )
    }

    // MARK: Scalars

    private enum Script { case hangul, japanese, latin, other }

    private static let scriptByLanguage: [String: Script] = [
        "ko": .hangul, "kor": .hangul,
        "en": .latin, "eng": .latin,
        "ja": .japanese, "jpn": .japanese
    ]

    private static func script(of scalar: Unicode.Scalar) -> Script {
        switch scalar.value {
        case 0xAC00 ... 0xD7A3, 0x1100 ... 0x11FF, 0x3130 ... 0x318F: return .hangul
        case 0x3040 ... 0x30FF, 0x3400 ... 0x4DBF, 0x4E00 ... 0x9FFF: return .japanese
        case 0x41 ... 0x5A, 0x61 ... 0x7A, 0xC0 ... 0x24F: return .latin
        default: return .other
        }
    }

    private static func isLetter(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter: return true
        default: return false
        }
    }

    /// Unicode White_Space plus the four information separators, which is
    /// what the trainer's `str.split()` treats as whitespace.
    private static func isSpace(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isWhitespace || (0x1C ... 0x1F).contains(scalar.value)
    }
}
