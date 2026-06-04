import Foundation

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
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        return blocks(in: normalized).enumerated().compactMap { offset, block in
            parseBlock(
                block,
                fallbackIndex: offset + 1,
                speakerColorMap: speakerColorMap,
                allowsSpeakerColorMapping: allowsSpeakerColorMapping
            )
        }
    }

    nonisolated static func parseTimestamp(_ value: String) -> TimeInterval? {
        let cleaned = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        let parts = cleaned.split(separator: ":")
        guard parts.count == 3 else { return nil }

        guard let hours = Double(parts[0]),
              let minutes = Double(parts[1]) else {
            return nil
        }
        let secondsParts = parts[2].split(separator: ".", omittingEmptySubsequences: false)
        guard let seconds = Double(secondsParts[0]) else { return nil }
        let milliseconds: Double
        if secondsParts.count == 2 {
            guard let fraction = Double(secondsParts[1]) else { return nil }
            milliseconds = fraction / pow(10, Double(secondsParts[1].count))
        } else if secondsParts.count == 1 {
            milliseconds = 0
        } else {
            return nil
        }
        return hours * 3600 + minutes * 60 + seconds + milliseconds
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
    ) -> SubtitleSegment? {
        let lines = block
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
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

        let textLines = lines.dropFirst(timeLineIndex + 1)
        let decodedLines = SRTSpeakerColorCodec.decodeLines(
            Array(textLines),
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

        return SubtitleSegment(
            index: Int(lines.first ?? "") ?? fallbackIndex,
            start: start,
            end: end,
            text: text,
            detail: nil,
            speakerLineAssignments: Array(speakerLineAssignments)
        )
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
