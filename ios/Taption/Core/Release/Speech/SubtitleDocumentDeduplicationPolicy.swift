import Foundation

/// Privacy-safe counts for one global deduplication and cut-straddle pass.
/// Never carries subtitle text.
nonisolated struct SubtitleDocumentDeduplicationMetrics: Equatable, Sendable {
    var inputRowCount = 0
    var outputRowCount = 0
    var exactDuplicateRemovedCount = 0
    var containmentDuplicateRemovedCount = 0
    var tailHeadTrimmedCount = 0
    var cutStraddleSplitCount = 0
    var cutStraddleSnappedCount = 0

    var totalModifiedCount: Int {
        exactDuplicateRemovedCount
            + containmentDuplicateRemovedCount
            + tailHeadTrimmedCount
            + cutStraddleSplitCount
            + cutStraddleSnappedCount
    }

    var automationFields: [String: AutomationLogValue] {
        [
            "dedup_input_row_count": .int(inputRowCount),
            "dedup_output_row_count": .int(outputRowCount),
            "dedup_exact_removed_count": .int(exactDuplicateRemovedCount),
            "dedup_containment_removed_count": .int(containmentDuplicateRemovedCount),
            "dedup_tail_head_trimmed_count": .int(tailHeadTrimmedCount),
            "cut_straddle_split_count": .int(cutStraddleSplitCount),
            "cut_straddle_snapped_count": .int(cutStraddleSnappedCount)
        ]
    }
}

nonisolated struct SubtitleDocumentDeduplicationResult: Equatable, Sendable {
    let rows: [WhisperRecognitionDraftRow]
    let metrics: SubtitleDocumentDeduplicationMetrics
}

/// Global, engine-agnostic deduplication and cut-straddle splitting policy run
/// across the final assembled subtitle rows regardless of source window ID or
/// cut boundaries.
nonisolated enum SubtitleDocumentDeduplicationPolicy {
    static let defaultMaximumDuplicateGapSeconds: TimeInterval = 1.5
    static let defaultMinimumSegmentDuration: TimeInterval = 0.5
    static let minimumContainmentKeyLength = 4
    static let minimumContainmentOverlapRatio = 0.35
    static let maximumContainmentGapSeconds: TimeInterval = 0.6
    static let maximumTailHeadGapSeconds: TimeInterval = 1.0

    static func normalizedComparisonKey(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    /// Final publication guard after VAD/cut alignment. A preview must not publish
    /// a one-frame cue even when the recognizer has not finalized its window yet.
    static func publishableCaptions(
        _ segments: [SubtitleSegment], fps: Double, editedIDs: Set<UUID>
    ) -> [SubtitleSegment] {
        var result: [SubtitleSegment] = []
        result.reserveCapacity(segments.count)
        var previousKey = ""
        var repeatEnd = -Double.infinity
        for segment in segments {
            if segment.isGap || editedIDs.contains(segment.id) {
                result.append(segment)
                previousKey = ""
                continue
            }
            let frames = (segment.end * fps).rounded() - (segment.start * fps).rounded()
            guard segment.end - segment.start + 1e-9 >= defaultMinimumSegmentDuration,
                  frames >= ceil(defaultMinimumSegmentDuration * fps) else { continue }
            let key = normalizedComparisonKey(segment.text)
            if !key.isEmpty, key == previousKey, let previous = result.last,
               previous.speaker == segment.speaker,
               segment.start - repeatEnd <= defaultMaximumDuplicateGapSeconds {
                // Advance across a chain of echoes without extending the surviving cue.
                repeatEnd = max(repeatEnd, segment.end)
                continue
            }
            result.append(segment)
            previousKey = key
            repeatEnd = segment.end
        }
        return result
    }

    /// Returns true when `candidate` duplicates any nearby row in `existing`
    /// (exact normalized match, containment duplicate, or major tail-head
    /// overlap). Used as an admission guard by STT2 assembly and empty-gap
    /// recovery so padded re-decodes never insert a repeat of an adjacent cue.
    static func isDuplicateOfExisting(
        _ candidate: WhisperRecognitionDraftRow,
        in existing: [WhisperRecognitionDraftRow],
        maximumGapSeconds: TimeInterval = defaultMaximumDuplicateGapSeconds
    ) -> Bool {
        let candKey = normalizedComparisonKey(candidate.text)
        guard !candKey.isEmpty else { return false }
        let candTokens = whitespaceTokens(candidate.text)
        let candStart = candidate.start
        let candEnd = max(candStart, candidate.end)
        let candSpan = max(0.001, candEnd - candStart)

        for other in existing {
            let otherStart = other.start
            let otherEnd = max(otherStart, other.end)
            guard candStart - otherEnd <= maximumGapSeconds,
                  otherStart - candEnd <= maximumGapSeconds else {
                continue
            }
            let otherKey = normalizedComparisonKey(other.text)
            guard !otherKey.isEmpty else { continue }

            // 1. Exact/normalized duplicate
            if candKey == otherKey {
                return true
            }

            // 2. Containment duplicate
            let shorter = candKey.count <= otherKey.count ? candKey : otherKey
            let longer = candKey.count <= otherKey.count ? otherKey : candKey
            if shorter.count >= minimumContainmentKeyLength,
               longer.contains(shorter) {
                let overlap = max(0, min(candEnd, otherEnd) - max(candStart, otherStart))
                let shorterSpan = max(0.001, min(candSpan, max(0.001, otherEnd - otherStart)))
                let gap = max(0, max(candStart - otherEnd, otherStart - candEnd))
                if overlap / shorterSpan >= minimumContainmentOverlapRatio
                    || gap <= maximumContainmentGapSeconds {
                    return true
                }
            }

            // 3. Significant tail-head token match covering >= 60% of candidate tokens
            if !candTokens.isEmpty {
                let gap = max(0, max(candStart - otherEnd, otherStart - candEnd))
                if gap <= 0.8 {
                    let otherTokens = whitespaceTokens(other.text)
                    let overlapCount: Int
                    if otherStart <= candStart {
                        overlapCount = tailHeadMatchTokenCount(
                            previousTokens: otherTokens,
                            nextTokens: candTokens
                        )
                    } else {
                        overlapCount = tailHeadMatchTokenCount(
                            previousTokens: candTokens,
                            nextTokens: otherTokens
                        )
                    }
                    if overlapCount > 0, Double(overlapCount) / Double(candTokens.count) >= 0.60 {
                        return true
                    }
                }
            }
        }
        return false
    }

    /// Splits non-user-edited rows that strictly straddle any cut boundary
    /// into disjoint left and right text segments (never cloning the full text
    /// onto both sides of the cut).
    static func splitStraddlingCutBoundaries(
        _ rows: [WhisperRecognitionDraftRow],
        wordTimings: [SubtitleWordTiming],
        cutBoundaryTimes: [TimeInterval],
        minimumSegmentDuration: TimeInterval = defaultMinimumSegmentDuration
    ) -> (rows: [WhisperRecognitionDraftRow], splitCount: Int, snappedCount: Int) {
        let cuts = normalizedCuts(cutBoundaryTimes)
        guard !cuts.isEmpty, !rows.isEmpty else {
            return (rows, 0, 0)
        }
        let sortedWords = wordTimings
            .filter { $0.start.isFinite && $0.end.isFinite && $0.end > $0.start }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
            }

        var working = rows
        var splitCount = 0
        var snappedCount = 0
        let edgeMargin: TimeInterval = 0.12

        for cut in cuts {
            var next: [WhisperRecognitionDraftRow] = []
            next.reserveCapacity(working.count)
            for row in working {
                guard row.state != .userEdited,
                      row.start.isFinite,
                      row.end.isFinite,
                      row.start + edgeMargin < cut,
                      cut < row.end - edgeMargin else {
                    next.append(row)
                    continue
                }
                let trimmed = row.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else {
                    next.append(row)
                    continue
                }

                // Prefer word timings whose midpoint sits inside [row.start, row.end].
                let matchingWords = sortedWords.filter { word in
                    guard word.start <= row.end + 0.05, word.end >= row.start - 0.05 else {
                        return false
                    }
                    let midpoint = word.start + (word.end - word.start) / 2
                    return midpoint >= row.start && midpoint <= row.end
                        && !word.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                if !matchingWords.isEmpty {
                    let leftWords = matchingWords.filter {
                        ($0.start + ($0.end - $0.start) / 2) < cut
                    }
                    let rightWords = matchingWords.filter {
                        ($0.start + ($0.end - $0.start) / 2) >= cut
                    }
                    let leftText = joinWordTexts(leftWords)
                    let rightText = joinWordTexts(rightWords)
                    let leftDuration = cut - row.start
                    let rightDuration = row.end - cut
                    if !leftText.isEmpty, !rightText.isEmpty,
                       leftDuration >= minimumSegmentDuration,
                       rightDuration >= minimumSegmentDuration {
                        next.append(rowWith(row, id: row.id, start: row.start, end: cut, text: leftText))
                        next.append(rowWith(row, id: UUID(), start: cut, end: row.end, text: rightText))
                        splitCount += 1
                        continue
                    }
                    if leftText.isEmpty, !rightText.isEmpty, rightDuration >= minimumSegmentDuration {
                        next.append(rowWith(row, id: row.id, start: cut, end: row.end, text: row.text))
                        snappedCount += 1
                        continue
                    }
                    if rightText.isEmpty, !leftText.isEmpty, leftDuration >= minimumSegmentDuration {
                        next.append(rowWith(row, id: row.id, start: row.start, end: cut, text: row.text))
                        snappedCount += 1
                        continue
                    }
                }

                // Fallback without usable word timings: never clone the text.
                let tokens = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                let leftDuration = cut - row.start
                let rightDuration = row.end - cut
                if min(leftDuration, rightDuration) <= 0.45 || tokens.count < 2 {
                    if leftDuration >= rightDuration, leftDuration >= minimumSegmentDuration {
                        next.append(rowWith(row, id: row.id, start: row.start, end: cut, text: trimmed))
                        snappedCount += 1
                    } else if rightDuration >= minimumSegmentDuration {
                        next.append(rowWith(row, id: row.id, start: cut, end: row.end, text: trimmed))
                        snappedCount += 1
                    } else {
                        next.append(row)
                    }
                    continue
                }

                if leftDuration >= minimumSegmentDuration, rightDuration >= minimumSegmentDuration {
                    let ratio = leftDuration / max(0.001, row.end - row.start)
                    let splitIndex = max(1, min(tokens.count - 1, Int((Double(tokens.count) * ratio).rounded())))
                    let leftText = tokens[..<splitIndex].joined(separator: " ")
                    let rightText = tokens[splitIndex...].joined(separator: " ")
                    next.append(rowWith(row, id: row.id, start: row.start, end: cut, text: leftText))
                    next.append(rowWith(row, id: UUID(), start: cut, end: row.end, text: rightText))
                    splitCount += 1
                } else {
                    next.append(row)
                }
            }
            working = next
        }

        return (working, splitCount, snappedCount)
    }

    /// Runs cut-straddle splitting followed by a single global deduplication
    /// pass across all rows (ignoring `sourceWindowID` and cut boundaries).
    static func deduplicated(
        _ rows: [WhisperRecognitionDraftRow],
        wordTimings: [SubtitleWordTiming] = [],
        cutBoundaryTimes: [TimeInterval] = []
    ) -> SubtitleDocumentDeduplicationResult {
        var metrics = SubtitleDocumentDeduplicationMetrics(inputRowCount: rows.count)
        guard !rows.isEmpty else {
            return SubtitleDocumentDeduplicationResult(rows: [], metrics: metrics)
        }

        let straddleResult = splitStraddlingCutBoundaries(
            rows,
            wordTimings: wordTimings,
            cutBoundaryTimes: cutBoundaryTimes
        )
        metrics.cutStraddleSplitCount = straddleResult.splitCount
        metrics.cutStraddleSnappedCount = straddleResult.snappedCount

        let sorted = straddleResult.rows.sorted(by: rowOrder)
        let sortedWords = wordTimings
            .filter { $0.start.isFinite && $0.end.isFinite && $0.end > $0.start }
            .sorted { lhs, rhs in
                lhs.start == rhs.start ? lhs.end < rhs.end : lhs.start < rhs.start
            }

        var kept: [WhisperRecognitionDraftRow] = []
        kept.reserveCapacity(sorted.count)

        // Compare a new echo to the last removed window too, not only the retained first cue.
        var echoEnd = -Double.infinity
        for candidate in sorted {
            let lastEchoEnd = echoEnd
            echoEnd = -Double.infinity
            var current = candidate
            let currKey = normalizedComparisonKey(current.text)
            guard !currKey.isEmpty else {
                kept.append(current)
                continue
            }
            guard let previous = kept.last else {
                kept.append(current)
                continue
            }
            let prevKey = normalizedComparisonKey(previous.text)
            guard !prevKey.isEmpty else {
                kept.append(current)
                continue
            }
            if (previous.state == .userEdited && current.state == .userEdited)
                || (previous.speakerID != nil && current.speakerID != nil && previous.speakerID != current.speakerID) {
                kept.append(current)
                continue
            }
            let gap = current.start - previous.end

            // 1. Exact / normalized duplicate
            if prevKey == currKey,
               current.start - max(previous.end, lastEchoEnd) <= defaultMaximumDuplicateGapSeconds {
                echoEnd = max(previous.end, current.end, lastEchoEnd)
                let keepCurrent = shouldPreferCandidateOverPrevious(previous: previous, candidate: current)
                if keepCurrent {
                    kept[kept.count - 1] = current
                }
                metrics.exactDuplicateRemovedCount += 1
                continue
            }

            // 2. Containment duplicate
            let shorterLen = min(prevKey.count, currKey.count)
            if shorterLen >= minimumContainmentKeyLength,
               (prevKey.contains(currKey) || currKey.contains(prevKey)) {
                let overlap = max(0, min(previous.end, current.end) - max(previous.start, current.start))
                let shorterSpan = max(0.001, min(
                    max(0.001, previous.end - previous.start),
                    max(0.001, current.end - current.start)
                ))
                if overlap / shorterSpan >= minimumContainmentOverlapRatio
                    || gap <= maximumContainmentGapSeconds {
                    let prevIsShorter = prevKey.count < currKey.count
                    if prevIsShorter {
                        if previous.state == .userEdited {
                            // Never drop a user-edited row.
                            kept.append(current)
                        } else {
                            kept[kept.count - 1] = current
                            metrics.containmentDuplicateRemovedCount += 1
                        }
                    } else {
                        if current.state == .userEdited {
                            kept.append(current)
                        } else {
                            metrics.containmentDuplicateRemovedCount += 1
                        }
                    }
                    continue
                }
            }

            // 3. Tail-head partial overlap trim (only for non-user-edited rows)
            if gap <= maximumTailHeadGapSeconds,
               previous.state != .userEdited,
               current.state != .userEdited {
                let prevRawTokens = previous.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                let currRawTokens = current.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
                let previousTokens = prevRawTokens.map(normalizedComparisonKey)
                let nextTokens = currRawTokens.map(normalizedComparisonKey)
                var overlapTokens = tailHeadMatchTokenCount(
                    previousTokens: previousTokens, nextTokens: nextTokens
                )
                // Short Korean words need both a window seam and a whole-word
                // match. Repetitions within one utterance are review-only.
                if overlapTokens == 0, previous.sourceWindowID != nil,
                   current.sourceWindowID != nil, previous.sourceWindowID != current.sourceWindowID,
                   let word = nextTokens.first, word == previousTokens.last,
                   word.count >= 2, word.count * 2 >= currKey.count,
                   word.unicodeScalars.allSatisfy({ (0xAC00...0xD7A3).contains($0.value) }) {
                    overlapTokens = 1
                }
                // A decoder may insert different spaces at the same seam.
                // Trim only a literal suffix/prefix, never a fuzzy lint match.
                let remainder = boundaryRemainder(
                    previous: previous.text, previousKey: prevKey, current: currKey, original: current.text
                )
                if overlapTokens > 0 || remainder != nil {
                    let nextText = remainder ?? currRawTokens.dropFirst(overlapTokens).joined(separator: " ")
                    guard let firstToken = nextText.split(whereSeparator: { $0.isWhitespace }).first else {
                        metrics.exactDuplicateRemovedCount += 1
                        continue
                    }
                    var nextStart = current.start
                    if current.start < previous.end {
                        let firstKeptKey = normalizedComparisonKey(String(firstToken))
                        if let wordMatch = sortedWords.first(where: { word in
                            word.start >= current.start - 0.05
                                && word.start < current.end - 0.1
                                && normalizedComparisonKey(word.text) == firstKeptKey
                        }) {
                            nextStart = min(max(current.start, wordMatch.start), max(current.start, current.end - 0.1))
                        } else {
                            nextStart = min(previous.end, max(current.start, current.end - 0.1))
                        }
                    }
                    current = rowWith(current, id: current.id, start: nextStart, end: current.end, text: nextText)
                    metrics.tailHeadTrimmedCount += 1
                }
            }

            kept.append(current)
        }

        metrics.outputRowCount = kept.count
        return SubtitleDocumentDeduplicationResult(rows: kept, metrics: metrics)
    }

    private static func boundaryRemainder(
        previous: String, previousKey: String, current: String, original: String
    ) -> String? {
        let count = current.count
        let minimum = max(minimumContainmentKeyLength, (count + 1) / 2)
        let maximum = min(previousKey.count, count - 1)
        guard maximum >= minimum else { return nil }
        for length in stride(from: maximum, through: minimum, by: -1)
            where previousKey.suffix(length).elementsEqual(current.prefix(length)) {
            // Do not match "drive" inside "overdrive" at the left edge.
            if current.first?.isASCII == true,
               let start = previous.indices.reversed().lazy.filter({
                   previous[$0].isLetter || previous[$0].isNumber
               }).dropFirst(length - 1).first, start != previous.startIndex {
                let before = previous[previous.index(before: start)]
                if before.isASCII && (before.isLetter || before.isNumber) { return nil }
            }
            var matched = 0
            for index in original.indices {
                let character = original[index]
                guard character.isLetter || character.isNumber else { continue }
                matched += 1
                guard matched == length else { continue }
                let tail = original[original.index(after: index)...]
                // Avoid cutting an English word in two ("drive" / "driver").
                if let next = tail.first, next.isLetter || next.isNumber,
                   character.isASCII && next.isASCII { return nil }
                let remainder = tail.drop { $0.isWhitespace || ",.?!，。！？、…".contains($0) }
                return String(remainder)
            }
        }
        return nil
    }

    private static func shouldPreferCandidateOverPrevious(
        previous: WhisperRecognitionDraftRow,
        candidate: WhisperRecognitionDraftRow
    ) -> Bool {
        if previous.state == .userEdited { return false }
        if candidate.state == .userEdited { return true }
        let previousTooShort = previous.end - previous.start + 1e-9 < defaultMinimumSegmentDuration
        let candidateTooShort = candidate.end - candidate.start + 1e-9 < defaultMinimumSegmentDuration
        if previousTooShort != candidateTooShort { return previousTooShort }
        guard let prevConf = previous.confidence, let currConf = candidate.confidence else {
            return false
        }
        return currConf >= prevConf + 0.02
    }

    private static func whitespaceTokens(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace })
            .map { normalizedComparisonKey(String($0)) }
            .filter { !$0.isEmpty }
    }

    /// Returns the longest suffix of `previousTokens` matching a prefix of
    /// `nextTokens` (at least 2 tokens, or 1 token with >= 4 normalized chars).
    private static func tailHeadMatchTokenCount(
        previousTokens: [String],
        nextTokens: [String]
    ) -> Int {
        let maxLen = min(previousTokens.count, nextTokens.count)
        guard maxLen >= 1 else { return 0 }
        for length in stride(from: maxLen, through: 1, by: -1) {
            let suffix = previousTokens[(previousTokens.count - length)...]
            let prefix = nextTokens[..<length]
            guard suffix.elementsEqual(prefix) else { continue }
            if length >= 2 || (length == 1 && (prefix.first?.count ?? 0) >= 4) {
                return length
            }
        }
        return 0
    }

    private static func joinWordTexts(_ words: [SubtitleWordTiming]) -> String {
        guard !words.isEmpty else { return "" }
        let raw = words.map(\.text).joined()
        return raw.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func normalizedCuts(_ cuts: [TimeInterval]) -> [TimeInterval] {
        var result: [TimeInterval] = []
        for raw in cuts where raw.isFinite && raw > 0 {
            result.append(raw)
        }
        result.sort()
        var deduped: [TimeInterval] = []
        for cut in result {
            if let last = deduped.last, abs(cut - last) < 0.05 { continue }
            deduped.append(cut)
        }
        return deduped
    }

    private static func rowWith(
        _ base: WhisperRecognitionDraftRow,
        id: UUID,
        start: TimeInterval,
        end: TimeInterval,
        text: String
    ) -> WhisperRecognitionDraftRow {
        WhisperRecognitionDraftRow(
            id: id,
            start: start,
            end: max(start, end),
            text: text,
            speakerID: base.speakerID,
            confidence: base.confidence,
            state: base.state,
            sourceWindowID: base.sourceWindowID
        )
    }

    private static func rowOrder(
        _ lhs: WhisperRecognitionDraftRow,
        _ rhs: WhisperRecognitionDraftRow
    ) -> Bool {
        if lhs.start != rhs.start { return lhs.start < rhs.start }
        if lhs.end != rhs.end { return lhs.end < rhs.end }
        return lhs.id.uuidString < rhs.id.uuidString
    }
}

/// Long-form segmentation planner shared by Apple Speech and Cloud STT so
/// multi-minute/hour recordings are periodically re-anchored at cut boundaries
/// or VAD silence gaps rather than accumulating drift across one whole-file pass.
nonisolated enum LongFormSTTSegmentPlanner {
    static func segments(
        duration: TimeInterval,
        vadSpeechRanges: [RecognitionTimeRange] = [],
        cutBoundaryTimes: [TimeInterval] = [],
        maximumSegmentDuration: TimeInterval,
        minimumSegmentDuration: TimeInterval = 1.5
    ) -> [RecognitionTimeRange] {
        guard duration.isFinite, duration > 0 else { return [] }
        let maxSeg = max(1, maximumSegmentDuration)
        let minSeg = max(0.5, minimumSegmentDuration)

        // Collect clean interior cuts spaced at least minSeg from boundaries.
        var interiorCuts: [TimeInterval] = []
        let sortedRawCuts = cutBoundaryTimes.filter { $0.isFinite && $0 > minSeg && $0 < duration - minSeg }.sorted()
        for cut in sortedRawCuts {
            let prev = interiorCuts.last ?? 0
            if cut - prev >= minSeg && duration - cut >= minSeg {
                interiorCuts.append(cut)
            }
        }

        if duration <= maxSeg && interiorCuts.isEmpty {
            return [RecognitionTimeRange(start: 0, end: duration)]
        }

        // Compute VAD silence gaps inside [0, duration].
        var normalizedVAD: [RecognitionTimeRange] = []
        normalizedVAD.reserveCapacity(vadSpeechRanges.count)
        for range in vadSpeechRanges {
            guard range.start.isFinite, range.end.isFinite, range.end > range.start else { continue }
            let clampedStart = max(0, range.start)
            let clampedEnd = min(duration, range.end)
            if clampedEnd > clampedStart {
                normalizedVAD.append(RecognitionTimeRange(start: clampedStart, end: clampedEnd))
            }
        }
        normalizedVAD.sort { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }
        var mergedVAD: [RecognitionTimeRange] = []
        for range in normalizedVAD {
            if let last = mergedVAD.last, range.start <= last.end {
                mergedVAD[mergedVAD.count - 1] = RecognitionTimeRange(start: last.start, end: max(last.end, range.end))
            } else {
                mergedVAD.append(range)
            }
        }
        var silenceGaps: [RecognitionTimeRange] = []
        if mergedVAD.count > 1 {
            for index in 0..<(mergedVAD.count - 1) {
                let gStart = mergedVAD[index].end
                let gEnd = mergedVAD[index + 1].start
                if gEnd > gStart {
                    silenceGaps.append(RecognitionTimeRange(start: gStart, end: gEnd))
                }
            }
        }

        var result: [RecognitionTimeRange] = []
        var cursor: TimeInterval = 0
        let epsilon = 1e-6
        while cursor < duration - epsilon {
            let remaining = duration - cursor
            if remaining <= maxSeg + epsilon {
                // Still split at any qualifying interior cut inside [cursor, duration].
                if let nextCut = interiorCuts.first(where: { $0 > cursor + minSeg && $0 < duration - minSeg }) {
                    result.append(RecognitionTimeRange(start: cursor, end: nextCut))
                    cursor = nextCut
                    continue
                }
                result.append(RecognitionTimeRange(start: cursor, end: duration))
                break
            }

            let target = cursor + maxSeg
            let searchStart = cursor + maxSeg * 0.6

            // Prefer cut boundaries first inside (cursor + minSeg, target].
            let eligibleCuts = interiorCuts.filter { $0 >= cursor + minSeg && $0 <= target + epsilon }
            if let cut = eligibleCuts.last {
                result.append(RecognitionTimeRange(start: cursor, end: cut))
                cursor = cut
                continue
            }

            // Otherwise split at the widest VAD silence gap overlapping [searchStart, target].
            let bestGap = silenceGaps
                .compactMap { gap -> (midpoint: TimeInterval, width: TimeInterval)? in
                    let lo = max(gap.start, searchStart)
                    let hi = min(gap.end, target)
                    guard hi > lo else { return nil }
                    return (lo + (hi - lo) / 2, gap.end - gap.start)
                }
                .max { lhs, rhs in
                    if lhs.width != rhs.width { return lhs.width < rhs.width }
                    return lhs.midpoint < rhs.midpoint
                }
            let splitPoint: TimeInterval
            if let bestGap, bestGap.midpoint >= cursor + minSeg, duration - bestGap.midpoint >= minSeg {
                splitPoint = bestGap.midpoint
            } else {
                splitPoint = min(target, duration)
            }
            result.append(RecognitionTimeRange(start: cursor, end: splitPoint))
            cursor = splitPoint
        }
        return result.isEmpty ? [RecognitionTimeRange(start: 0, end: duration)] : result
    }
}

/// Measures systematic start-time offset between STT rows and isolated VAD
/// speech onsets so drift on long recordings is visible in automation logs.
nonisolated enum STTSyncDriftAudit {
    struct Report: Equatable, Sendable {
        let comparedRowCount: Int
        let medianStartOffsetSeconds: TimeInterval
        let p90AbsOffsetSeconds: TimeInterval
        let maxAbsOffsetSeconds: TimeInterval
        let driftDetected: Bool

        var automationFields: [String: AutomationLogValue] {
            [
                "sync_drift_compared_row_count": .int(comparedRowCount),
                "sync_drift_median_offset_sec": .double(medianStartOffsetSeconds),
                "sync_drift_p90_abs_offset_sec": .double(p90AbsOffsetSeconds),
                "sync_drift_max_abs_offset_sec": .double(maxAbsOffsetSeconds),
                "sync_drift_detected": .bool(driftDetected)
            ]
        }
    }

    static func audit(
        rows: [WhisperRecognitionDraftRow],
        vadSpeechRanges: [RecognitionTimeRange],
        searchToleranceSeconds: TimeInterval = 1.5,
        minimumSampleCount: Int = 5,
        driftThresholdSeconds: TimeInterval = 0.15
    ) -> Report {
        let onsets = vadSpeechRanges
            .filter { $0.start.isFinite && $0.end.isFinite && $0.end > $0.start }
            .map(\.start)
            .sorted()
        guard !onsets.isEmpty else {
            return Report(
                comparedRowCount: 0,
                medianStartOffsetSeconds: 0,
                p90AbsOffsetSeconds: 0,
                maxAbsOffsetSeconds: 0,
                driftDetected: false
            )
        }
        var signedOffsets: [TimeInterval] = []
        for row in rows where row.start.isFinite && !row.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            // Find closest VAD speech onset within ±searchToleranceSeconds.
            let matches = onsets.filter { abs(row.start - $0) <= searchToleranceSeconds }
            guard matches.count == 1, let onset = matches.first else { continue }
            signedOffsets.append(row.start - onset)
        }
        guard !signedOffsets.isEmpty else {
            return Report(
                comparedRowCount: 0,
                medianStartOffsetSeconds: 0,
                p90AbsOffsetSeconds: 0,
                maxAbsOffsetSeconds: 0,
                driftDetected: false
            )
        }
        signedOffsets.sort()
        let median: TimeInterval
        let mid = signedOffsets.count / 2
        if signedOffsets.count.isMultiple(of: 2) {
            median = (signedOffsets[mid - 1] + signedOffsets[mid]) / 2
        } else {
            median = signedOffsets[mid]
        }
        let absOffsets: [TimeInterval] = signedOffsets.map { abs($0) }.sorted()
        let scaledP90 = Double(absOffsets.count - 1) * 0.9
        let p90Index = min(absOffsets.count - 1, Int(scaledP90.rounded()))
        let p90: TimeInterval = absOffsets[p90Index]
        let maxAbs: TimeInterval = absOffsets.last ?? 0
        let detected = signedOffsets.count >= minimumSampleCount && abs(median) >= driftThresholdSeconds
        return Report(
            comparedRowCount: signedOffsets.count,
            medianStartOffsetSeconds: median,
            p90AbsOffsetSeconds: p90,
            maxAbsOffsetSeconds: maxAbs,
            driftDetected: detected
        )
    }
}
