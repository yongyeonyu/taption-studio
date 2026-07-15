import Foundation

nonisolated struct VoiceInputVADSegment: Equatable, Sendable {
    let startTime: TimeInterval
    let endTime: TimeInterval
    let detectorSource: String?
    let confidence: Double?

    init(
        startTime: TimeInterval,
        endTime: TimeInterval,
        detectorSource: String? = nil,
        confidence: Double? = nil
    ) {
        let normalizedStart = max(0, startTime.isFinite ? startTime : 0)
        let normalizedEnd = max(0, endTime.isFinite ? endTime : normalizedStart)
        self.startTime = min(normalizedStart, normalizedEnd)
        self.endTime = max(normalizedStart, normalizedEnd)
        self.detectorSource = Self.normalizedDetectorSource(detectorSource)
        self.confidence = confidence?.isFinite == true ? confidence : nil
    }

    private static func normalizedDetectorSource(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

nonisolated struct VoiceInputVADTranscription: Equatable, Sendable {
    let segment: VoiceInputVADSegment
    let chunks: [AppleSpeechTranscriptionChunk]

    init(segment: VoiceInputVADSegment, chunks: [AppleSpeechTranscriptionChunk]) {
        self.segment = segment
        self.chunks = chunks
    }
}

enum VoiceInputVADSegmentMapper {
    static func subtitleSegments(
        from transcriptions: [VoiceInputVADTranscription],
        minimumDuration: TimeInterval = 0.1,
        fallbackSourceLabel: String? = nil
    ) -> [SubtitleSegment] {
        let safeMinimumDuration = max(0.1, minimumDuration)
        let normalizedRows = transcriptions
            .compactMap { transcription -> NormalizedSubtitleRow? in
                let text = mergedTranscript(from: transcription.chunks)
                guard !text.isEmpty else { return nil }

                let start = transcription.segment.startTime
                let end = max(start + safeMinimumDuration, transcription.segment.endTime)
                let source = resolvedSourceLabel(
                    chunks: transcription.chunks,
                    fallbackSourceLabel: fallbackSourceLabel,
                    detectorSource: transcription.segment.detectorSource
                )
                let speaker = resolvedSpeaker(from: transcription.chunks)

                return NormalizedSubtitleRow(
                    start: start,
                    end: end,
                    text: text,
                    speaker: speaker,
                    source: source
                )
            }
            .sorted { lhs, rhs in
                if lhs.start != rhs.start { return lhs.start < rhs.start }
                if lhs.end != rhs.end { return lhs.end < rhs.end }
                return lhs.text < rhs.text
            }

        var nonOverlappingRows: [NormalizedSubtitleRow] = []
        nonOverlappingRows.reserveCapacity(normalizedRows.count)

        for row in normalizedRows {
            var adjustedRow = row
            if let previous = nonOverlappingRows.last,
               adjustedRow.start < previous.end {
                adjustedRow.start = previous.end
            }
            guard adjustedRow.end - adjustedRow.start >= safeMinimumDuration else {
                continue
            }
            nonOverlappingRows.append(adjustedRow)
        }

        return nonOverlappingRows.enumerated().map { offset, row in
            SubtitleSegment(
                index: offset + 1,
                start: row.start,
                end: row.end,
                text: row.text,
                speaker: row.speaker,
                speakerLineAssignments: nil,
                isGap: false,
                source: row.source
            )
        }
    }

    private struct NormalizedSubtitleRow: Equatable, Sendable {
        var start: TimeInterval
        let end: TimeInterval
        let text: String
        let speaker: String?
        let source: String?
    }

    private static func mergedTranscript(from chunks: [AppleSpeechTranscriptionChunk]) -> String {
        let orderedChunks = chunks
            .filter(\.isFinal)
            .sorted { lhs, rhs in
                if lhs.startTime != rhs.startTime { return lhs.startTime < rhs.startTime }
                if lhs.endTime != rhs.endTime { return lhs.endTime < rhs.endTime }
                return lhs.text < rhs.text
            }

        var textFragments: [String] = []
        textFragments.reserveCapacity(orderedChunks.count)

        for chunk in orderedChunks {
            let normalized = normalizedText(chunk.text)
            guard !normalized.isEmpty else { continue }

            if let lastIndex = textFragments.indices.last {
                let previous = textFragments[lastIndex]
                if previous.caseInsensitiveCompare(normalized) == .orderedSame {
                    continue
                }
                if normalized.range(of: previous, options: [.caseInsensitive, .diacriticInsensitive]) != nil,
                   normalized.count >= previous.count {
                    textFragments[lastIndex] = normalized
                    continue
                }
                if previous.range(of: normalized, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                    continue
                }
            }

            textFragments.append(normalized)
        }

        return textFragments.joined(separator: " ")
    }

    private static func resolvedSourceLabel(
        chunks: [AppleSpeechTranscriptionChunk],
        fallbackSourceLabel: String?,
        detectorSource: String?
    ) -> String? {
        if let chunk = chunks.first(where: \.isFinal) ?? chunks.first {
            return SpeechAutoCaptionSegmentMapper.sourceLabel(for: chunk)
        }
        return normalizedText(fallbackSourceLabel ?? detectorSource)
    }

    private static func resolvedSpeaker(from chunks: [AppleSpeechTranscriptionChunk]) -> String? {
        let finalChunks = chunks.filter(\.isFinal)
        for chunk in finalChunks {
            if let speaker = normalizedSpeaker(chunk.speaker) {
                return speaker
            }
        }
        for chunk in chunks {
            if let speaker = normalizedSpeaker(chunk.speaker) {
                return speaker
            }
        }
        return nil
    }

    private static func normalizedText(_ text: String?) -> String {
        guard let text else { return "" }
        return text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func normalizedSpeaker(_ speaker: String?) -> String? {
        let normalized = normalizedText(speaker)
        return normalized.isEmpty ? nil : normalized
    }
}
