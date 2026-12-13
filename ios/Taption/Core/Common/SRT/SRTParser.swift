import Foundation
import FinalierProjectFormatKit

enum SRTParser {
    nonisolated static func parse(_ text: String) -> [SubtitleSegment] {
        parse(
            text,
            speakerColorMap: [:],
            allowsSpeakerColorMapping: false
        )
    }

    nonisolated static func parse(
        _ text: String,
        speakerColorMap: [String: String],
        allowsSpeakerColorMapping: Bool
    ) -> [SubtitleSegment] {
        parseWithEmphasis(
            text,
            speakerColorMap: speakerColorMap,
            allowsSpeakerColorMapping: allowsSpeakerColorMapping
        ).segments
    }

    /// EMPHDS1213 stage 6: also returns the `<b>/<i>/<u>` and inner emphasis
    /// colour tags as emphasis keyed by the parsed captions' IDs.
    nonisolated static func parseWithEmphasis(
        _ text: String,
        speakerColorMap: [String: String],
        allowsSpeakerColorMapping: Bool
    ) -> (segments: [SubtitleSegment], emphasis: SubtitleEmphasis) {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        var emphasis = SubtitleEmphasis.empty
        let segments = blocks(in: normalized).enumerated().compactMap { offset, block -> SubtitleSegment? in
            guard let parsed = parseBlock(
                block,
                fallbackIndex: offset + 1,
                speakerColorMap: speakerColorMap,
                allowsSpeakerColorMapping: allowsSpeakerColorMapping
            ) else { return nil }
            for span in parsed.spans {
                emphasis = emphasis.adding(span, to: parsed.segment.id, text: parsed.segment.text)
            }
            return parsed.segment
        }
        return (segments, emphasis)
    }

    nonisolated static func parseTimestamp(_ value: String) -> TimeInterval? {
        TaptionSRTTimestampCodec.parse(value)
    }

    private nonisolated static func blocks(in text: String) -> [String] {
        var result: [String] = []
        var current: [String] = []

        for line in text.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !current.isEmpty {
                    result.append(current.joined(separator: "\n"))
                    current.removeAll()
                }
            } else {
                current.append(line)
            }
        }

        if !current.isEmpty {
            result.append(current.joined(separator: "\n"))
        }
        return result
    }

    private nonisolated static func parseBlock(
        _ block: String,
        fallbackIndex: Int,
        speakerColorMap: [String: String],
        allowsSpeakerColorMapping: Bool
    ) -> (segment: SubtitleSegment, spans: [SubtitleEmphasisSpan])? {
        let rawLines = block
            .split(separator: "\n")
            .map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let lines = rawLines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard lines.count >= 2,
              let timeLineIndex = lines.firstIndex(where: { $0.contains("-->") }) else {
            return nil
        }

        let timeLine = lines[timeLineIndex].components(separatedBy: "-->")
        guard timeLine.count == 2,
              let start = parseTimestamp(timeLine[0]),
              let end = parseTimestamp(timeLine[1]) else {
            return nil
        }

        let extracted = rawLines.dropFirst(timeLineIndex + 1).map(SubtitleEmphasisSRTImport.extract)
        let textLines = extracted.map(\.line)
        let decodedLines = SRTSpeakerColorCodec.decodeLines(
            textLines,
            speakerColorMap: speakerColorMap,
            allowsSpeakerColorMapping: allowsSpeakerColorMapping
        )
        let text = decodedLines
            .map(\.text)
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        guard !text.isEmpty else { return nil }

        let speakerLineAssignments = decodedLines
            .map(\.speakerID)
            .prefix(text.components(separatedBy: "\n").count)

        // Emphasis follows each source line to its decoded line; a text art
        // keeps none.
        var spans: [SubtitleEmphasisSpan] = []
        if !FeaturePhoneArtPolicy.isArt(text) {
            var lineIndex = 0
            for item in extracted {
                let count = SRTSpeakerColorCodec.decodeLines(
                    [item.line], speakerColorMap: [:], allowsSpeakerColorMapping: false
                ).count
                if count == 1 {
                    spans += SubtitleEmphasisSRTImport.spans(item.runs, line: lineIndex)
                }
                lineIndex += count
            }
        }

        let segment = SubtitleSegment(
            index: Int(lines.first ?? "") ?? fallbackIndex,
            start: start,
            end: end,
            text: text,
            detail: nil,
            speakerLineAssignments: Array(speakerLineAssignments)
        )
        return (segment, spans)
    }
}

enum PlainTextSubtitleSeedParser {
    nonisolated static let defaultSegmentDuration: TimeInterval = 2.0

    nonisolated static func parse(
        _ text: String,
        segmentDuration: TimeInterval = defaultSegmentDuration
    ) -> [SubtitleSegment] {
        let resolvedDuration: TimeInterval
        if segmentDuration.isFinite {
            resolvedDuration = max(0.1, segmentDuration)
        } else {
            resolvedDuration = defaultSegmentDuration
        }

        var segments: [SubtitleSegment] = []
        let lines = normalizedLines(in: text)
        segments.reserveCapacity(lines.count)

        var startTime: TimeInterval = 0
        for (offset, line) in lines.enumerated() {
            let endTime = startTime + resolvedDuration
            segments.append(
                SubtitleSegment(
                    index: offset + 1,
                    start: startTime,
                    end: endTime,
                    text: line,
                    source: "plain_text_seed"
                )
            )
            startTime = endTime
        }

        return segments
    }

    private nonisolated static func normalizedLines(in text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")

        return normalized
            .split(separator: "\n", omittingEmptySubsequences: false)
            .compactMap { rawLine in
                let line = rawLine
                    .replacingOccurrences(of: "\t", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty else { return nil }
                return line
            }
    }
}
