import Foundation

enum SRTFormatter {
    nonisolated static func format(_ segments: [SubtitleSegment]) -> String {
        guard !segments.isEmpty else { return "" }

        var blocks: [String] = []
        blocks.reserveCapacity(segments.count)
        var cueIndex = 1

        for segment in segments {
            guard shouldFormat(segment) else { continue }
            blocks.append(formatCue(index: cueIndex, segment: segment))
            cueIndex += 1
        }

        return blocks.joined(separator: "\n\n")
    }

    nonisolated static func formatCue(index: Int, segment: SubtitleSegment) -> String {
        let start = timestampString(for: segment.start)
        let end = timestampString(for: normalizedEndTime(segment.end, start: segment.start))
        let text = normalizedText(segment.text)

        var lines: [String] = [
            String(index),
            "\(start) --> \(end)"
        ]

        if !text.isEmpty {
            lines.append(contentsOf: text.components(separatedBy: "\n"))
        }

        return lines.joined(separator: "\n")
    }

    nonisolated static func timestampString(for time: TimeInterval) -> String {
        let clamped = max(0, time.isFinite ? time : 0)
        let totalMilliseconds = Int((clamped * 1000).rounded())
        let milliseconds = totalMilliseconds % 1000
        let totalSeconds = totalMilliseconds / 1000
        let seconds = totalSeconds % 60
        let totalMinutes = totalSeconds / 60
        let minutes = totalMinutes % 60
        let hours = totalMinutes / 60

        return String(
            format: "%02d:%02d:%02d,%03d",
            hours,
            minutes,
            seconds,
            milliseconds
        )
    }

    private nonisolated static func normalizedEndTime(_ end: TimeInterval, start: TimeInterval) -> TimeInterval {
        let clampedStart = max(0, start.isFinite ? start : 0)
        let clampedEnd = max(0, end.isFinite ? end : 0)
        return max(clampedEnd, clampedStart + 0.1)
    }

    private nonisolated static func shouldFormat(_ segment: SubtitleSegment) -> Bool {
        guard !segment.isGap else { return false }
        let text = normalizedText(segment.text)
        return !text.isEmpty && text != "\u{200B}"
    }

    private nonisolated static func normalizedText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
