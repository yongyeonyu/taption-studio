import Foundation

/// A recovery window is a half-open range on the original frame grid. VAD is
/// deliberately not an input: a false silence classification is the reason
/// this pass exists. Decoder input stays bounded even for an empty long video.
nonisolated struct WhisperRecognitionEmptyGapWindow: Equatable, Sendable {
    let startFrame: Int
    let endFrame: Int
    let fps: Double

    var range: WhisperRecognitionSTT2RecheckRange {
        .init(start: Double(startFrame) / fps, end: Double(endFrame) / fps,
              reasons: [.missingSpeech], sourceRowIDs: [], primaryConfidence: nil)
    }
}

nonisolated enum WhisperRecognitionEmptyGapPolicy {
    static let maximumWindowSeconds: Double = 30

    static func windows(
        enabled: Bool, rows: [WhisperRecognitionDraftRow],
        protectedRanges: [RecognitionTimeRange], duration: Double, fps: Double,
        cutBoundaryTimes: [TimeInterval] = []
    ) -> [WhisperRecognitionEmptyGapWindow] {
        guard enabled, duration.isFinite, duration > 0, fps.isFinite, fps > 0,
              duration * fps < Double(Int.max), maximumWindowSeconds * fps < Double(Int.max) else { return [] }
        let total = Int((duration * fps).rounded(.down))
        let limit = max(1, Int((maximumWindowSeconds * fps).rounded(.down)))
        let cutFrames = cutBoundaryTimes
            .filter { $0.isFinite && $0 > 0 && $0 < duration }
            .map { Int(($0 * fps).rounded()) }
            .filter { $0 > 0 && $0 < total }
            .sorted()
        let occupied = rows.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { RecognitionTimeRange(start: $0.start, end: $0.end) } + protectedRanges
        let frames = occupied.compactMap { range -> Range<Int>? in
            guard range.start.isFinite, range.end.isFinite, range.end > range.start else { return nil }
            let start = Int((min(duration, max(0, range.start)) * fps).rounded(.down))
            let end = min(total, Int((min(duration, max(0, range.end)) * fps).rounded(.up)))
            return end > start ? start..<end : nil
        }.sorted { $0.lowerBound < $1.lowerBound }
        var cursor = 0
        var result: [WhisperRecognitionEmptyGapWindow] = []
        func appendGap(until end: Int) {
            while cursor < end {
                var upper = cursor + min(limit, end - cursor)
                if let interiorCut = cutFrames.first(where: { $0 > cursor && $0 < upper }) {
                    upper = interiorCut
                }
                result.append(.init(startFrame: cursor, endFrame: upper, fps: fps))
                cursor = upper
            }
        }
        for range in frames {
            appendGap(until: range.lowerBound)
            cursor = max(cursor, range.upperBound)
        }
        appendGap(until: total)
        return result
    }

    static func candidates(
        _ rows: [WhisperRecognitionDraftRow], in window: WhisperRecognitionEmptyGapWindow,
        occupied: [WhisperRecognitionDraftRow], protectedRanges: [RecognitionTimeRange]
    ) -> [WhisperRecognitionDraftRow] {
        var accepted: [WhisperRecognitionDraftRow] = []
        for row in rows.sorted(by: rowOrder) {
            guard row.start.isFinite, row.end.isFinite, row.end > row.start,
                  row.state == .stableDraft || row.state == .finalized,
                  let confidence = row.confidence, confidence.isFinite,
                  confidence >= WhisperRecognitionSelectiveSTT2Planner.lowConfidenceThreshold,
                  !normalizedText(row.text).isEmpty else { continue }
            let start = FrameClockSync.frame(for: min(window.range.end, max(window.range.start, row.start)), fps: window.fps)
            let end = FrameClockSync.frame(for: min(window.range.end, max(window.range.start, row.end)), fps: window.fps)
            guard end > start else { continue }
            let lower = Double(start) / window.fps
            let upper = Double(end) / window.fps
            let candidateRow = WhisperRecognitionDraftRow(
                id: row.id, start: lower, end: upper, text: row.text,
                speakerID: row.speakerID, confidence: row.confidence,
                state: .finalized, sourceWindowID: row.sourceWindowID
            )
            guard !protectedRanges.contains(where: { overlaps(lower, upper, $0.start, $0.end) }),
                  !(occupied + accepted).contains(where: {
                      $0.id == row.id || overlaps(lower, upper, $0.start, $0.end)
                  }),
                  !SubtitleDocumentDeduplicationPolicy.isDuplicateOfExisting(
                    candidateRow,
                    in: occupied + accepted
                  ) else { continue }
            accepted.append(candidateRow)
        }
        return accepted
    }

    /// Silence is not evidence of missing speech. Require independent STT2
    /// support for the recovered text; disagreement stays empty. Ignore only
    /// punctuation/spacing/case, not the actual words or Korean characters.
    static func confirmed(
        primary: [WhisperRecognitionDraftRow], secondary: [WhisperRecognitionDraftRow],
        secondaryWordTimings: [SubtitleWordTiming] = []
    ) -> [WhisperRecognitionDraftRow] {
        primary.filter { row in
            let matches = secondary.filter { other in
                guard other.state == .stableDraft || other.state == .finalized,
                      other.start.isFinite, other.end.isFinite, other.end > other.start,
                      let confidence = other.confidence, confidence.isFinite,
                      confidence >= WhisperRecognitionSelectiveSTT2Planner.lowConfidenceThreshold else { return false }
                let overlap = min(row.end, other.end) - max(row.start, other.start)
                return overlap > 0 && overlap / min(row.end - row.start, other.end - other.start) >= 0.5
            }.sorted(by: rowOrder)
            let text = normalizedText(row.text)
            guard !text.isEmpty else { return false }
            let secondaryText = normalizedText(matches.map(\.text).joined(separator: " "))
            if matches.contains(where: { normalizedText($0.text) == text }) || secondaryText == text {
                return true
            }
            // Different segmentation can attach a neighbouring word to STT2's
            // row. Only aligned words may exclude that context: substring or
            // fuzzy text matching alone would also admit silence hallucinations.
            let aligned = secondaryWordTimings.filter { word in
                let middle = word.start + (word.end - word.start) / 2
                return word.start.isFinite && word.end.isFinite && word.end > word.start
                    && matches.contains { middle >= $0.start && middle < $0.end }
            }.sorted { $0.start == $1.start ? $0.end < $1.end : $0.start < $1.start }
            guard !aligned.isEmpty,
                  normalizedText(aligned.map(\.text).joined()) == secondaryText else { return false }
            let inCandidate = aligned.filter { word in
                let middle = word.start + (word.end - word.start) / 2
                return middle >= row.start && middle < row.end
            }
            return !inCandidate.isEmpty
                && inCandidate.allSatisfy {
                    $0.probability.isFinite
                        && $0.probability >= WhisperRecognitionSelectiveSTT2Planner.lowConfidenceThreshold
                }
                && normalizedText(inCandidate.map(\.text).joined()) == text
        }
    }

    static func rowOrder(_ lhs: WhisperRecognitionDraftRow, _ rhs: WhisperRecognitionDraftRow) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        return lhs.id.uuidString < rhs.id.uuidString
    }

    private static func overlaps(_ start: Double, _ end: Double, _ otherStart: Double, _ otherEnd: Double) -> Bool {
        min(end, otherEnd) > max(start, otherStart)
    }

    private static func normalizedText(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.lowercased().filter { $0.isLetter || $0.isNumber }
    }
}

nonisolated struct WhisperRecognitionEmptyGapResult: Sendable {
    let rows: [WhisperRecognitionDraftRow]
    let wordTimings: [SubtitleWordTiming]
    let rawSecondaryRows: [WhisperRecognitionDraftRow]
    let provenances: [SpeechAnalysisProvenance]
    let primaryWindowCount: Int
    let verificationWindowCount: Int
    let candidateCount: Int
}

/// Request-local values only. A prepared scan never owns a model graph and
/// cannot publish until the independent secondary pass has confirmed it.
nonisolated struct WhisperRecognitionEmptyGapPreparation: Sendable {
    struct Candidate: Sendable {
        let window: WhisperRecognitionEmptyGapWindow
        let rows: [WhisperRecognitionDraftRow]
        let words: [SubtitleWordTiming]
    }
    let baseline: [WhisperRecognitionDraftRow]
    let work: [Candidate]
    let provenances: [SpeechAnalysisProvenance]
    let primaryWindowCount: Int
    let candidateCount: Int
}

/// Owns one finite recovery pass. Closures are the existing installed-model
/// adapters; tests inject distinct primary/secondary outputs and cancellation.
@MainActor
enum WhisperRecognitionEmptyGapRunner {
    static func run(
        windows: [WhisperRecognitionEmptyGapWindow], baseline: [WhisperRecognitionDraftRow],
        checkpoint: () throws -> Void,
        protectedRanges: () -> [RecognitionTimeRange],
        primary: (WhisperRecognitionSTT2RecheckRange) async throws -> WhisperRecognitionSTT2TranscriptionOutput,
        releasePrimary: () async -> Void,
        secondary: (WhisperRecognitionSTT2RecheckRange) async throws -> WhisperRecognitionSTT2TranscriptionOutput,
        progress: (_ verifying: Bool, _ completed: Int, _ total: Int) -> Void
    ) async throws -> WhisperRecognitionEmptyGapResult {
        let prepared = try await prepare(
            windows: windows, baseline: baseline, checkpoint: checkpoint,
            protectedRanges: protectedRanges, primary: primary,
            releasePrimary: releasePrimary, progress: progress
        )
        return try await verify(prepared, checkpoint: checkpoint,
                                protectedRanges: protectedRanges, secondary: secondary, progress: progress)
    }

    /// Called while the STT1 model is still resident. Releases it on success
    /// and failure before any STT2 model is allowed to load.
    static func prepare(
        windows: [WhisperRecognitionEmptyGapWindow], baseline: [WhisperRecognitionDraftRow],
        checkpoint: () throws -> Void,
        protectedRanges: () -> [RecognitionTimeRange],
        primary: (WhisperRecognitionSTT2RecheckRange) async throws -> WhisperRecognitionSTT2TranscriptionOutput,
        releasePrimary: () async -> Void,
        progress: (_ verifying: Bool, _ completed: Int, _ total: Int) -> Void
    ) async throws -> WhisperRecognitionEmptyGapPreparation {
        var work: [WhisperRecognitionEmptyGapPreparation.Candidate] = []
        var candidates: [WhisperRecognitionDraftRow] = []
        var provenances: [SpeechAnalysisProvenance] = []
        do {
            for (index, window) in windows.enumerated() {
                try checkpoint()
                progress(false, index, windows.count)
                let output = try await primary(window.range)
                try checkpoint()
                let rows = WhisperRecognitionEmptyGapPolicy.candidates(
                    output.rows, in: window, occupied: baseline + candidates, protectedRanges: protectedRanges()
                )
                if !rows.isEmpty {
                    candidates += rows
                    work.append(.init(window: window, rows: rows, words: output.wordTimings))
                    provenances += output.speechAnalysisProvenances
                }
                progress(false, index + 1, windows.count)
            }
        } catch {
            await releasePrimary()
            throw error
        }
        // The two Core ML model graphs must never overlap in memory.
        await releasePrimary()
        return .init(baseline: baseline, work: work, provenances: provenances,
                     primaryWindowCount: windows.count, candidateCount: candidates.count)
    }

    /// Full comparison may run between prepare and verify using the same STT2
    /// model. Recheck live edits and cancellation after that suspension too.
    static func verify(
        _ prepared: WhisperRecognitionEmptyGapPreparation,
        checkpoint: () throws -> Void,
        protectedRanges: () -> [RecognitionTimeRange],
        secondary: (WhisperRecognitionSTT2RecheckRange) async throws -> WhisperRecognitionSTT2TranscriptionOutput,
        progress: (_ verifying: Bool, _ completed: Int, _ total: Int) -> Void
    ) async throws -> WhisperRecognitionEmptyGapResult {
        let baseline = prepared.baseline
        let work = prepared.work
        var provenances = prepared.provenances
        var recovered: [WhisperRecognitionDraftRow] = []
        var words: [SubtitleWordTiming] = []
        var rawSecondary: [WhisperRecognitionDraftRow] = []
        var verificationCount = 0
        for (index, item) in work.enumerated() {
            try checkpoint()
            let (window, rows, rowWords) = (item.window, item.rows, item.words)
            let eligible = WhisperRecognitionEmptyGapPolicy.candidates(
                rows, in: window, occupied: baseline + recovered, protectedRanges: protectedRanges()
            )
            guard let start = eligible.map(\.start).min(), let end = eligible.map(\.end).max() else { continue }
            progress(true, index, work.count)
            verificationCount += 1
            let output = try await secondary(.init(start: start, end: end, reasons: [.missingSpeech],
                                                  sourceRowIDs: Set(eligible.map(\.id)), primaryConfidence: nil))
            try checkpoint()
            rawSecondary += output.rows
            let verified = WhisperRecognitionEmptyGapPolicy.confirmed(
                primary: eligible, secondary: output.rows, secondaryWordTimings: output.wordTimings
            )
            let accepted = WhisperRecognitionEmptyGapPolicy.candidates(
                verified, in: window, occupied: baseline + recovered, protectedRanges: protectedRanges()
            )
            recovered += accepted
            words += rowWords.filter { word in
                let middle = word.start + (word.end - word.start) / 2
                return accepted.contains { middle >= $0.start && middle < $0.end }
            }
            provenances += output.speechAnalysisProvenances
            progress(true, index + 1, work.count)
        }
        try checkpoint()
        // Edits can arrive during a later window. Recheck every previously
        // accepted cue against the final protected-range snapshot as well.
        recovered = recovered.filter { row in
            !protectedRanges().contains { min(row.end, $0.end) > max(row.start, $0.start) }
        }
        words = words.filter { word in
            let middle = word.start + (word.end - word.start) / 2
            return recovered.contains { middle >= $0.start && middle < $0.end }
        }
        return .init(rows: recovered.sorted(by: WhisperRecognitionEmptyGapPolicy.rowOrder),
                     wordTimings: words, rawSecondaryRows: rawSecondary,
                     provenances: SpeechAnalysisProvenance.normalized(provenances),
                     primaryWindowCount: prepared.primaryWindowCount, verificationWindowCount: verificationCount,
                     candidateCount: prepared.candidateCount)
    }
}
