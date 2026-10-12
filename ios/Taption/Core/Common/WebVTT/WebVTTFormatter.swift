import Foundation
import TaptionProjectFormatKit

enum WebVTTFormatter {
    nonisolated static func format(_ segments: [SubtitleSegment]) -> String {
        let cueIndexes = SubtitleSegmentIndexing.exportCueIndexByID(
            for: segments,
            shouldInclude: shouldFormat
        )
        let cues = segments.compactMap { segment -> String? in
            guard let cueIndex = cueIndexes[segment.id] else { return nil }
            return formatCue(index: cueIndex, segment: segment)
        }
        guard !cues.isEmpty else { return "WEBVTT\n\n" }
        return (["WEBVTT"] + cues).joined(separator: "\n\n") + "\n"
    }

    nonisolated static func formatCue(index: Int, segment: SubtitleSegment) -> String {
        let start = SRTFormatter.timestampString(for: segment.start)
            .replacingOccurrences(of: ",", with: ".")
        let end = SRTFormatter.timestampString(for: normalizedEndTime(segment.end, start: segment.start))
            .replacingOccurrences(of: ",", with: ".")
        let lines = normalizedLines(segment.text)
        let assignments = SpeakerPresentation.lineAssignments(
            storedAssignments: segment.speakerLineAssignments,
            fallbackSpeaker: segment.speaker,
            lineCount: lines.count
        )
        let payload = lines.enumerated().map { offset, line in
            let escaped = escape(line)
            guard assignments.indices.contains(offset),
                  let slot = SpeakerPresentation.slotIfKnown(for: assignments[offset]) else {
                return escaped
            }
            return "<v \(escape(slot.name))>\(escaped)</v>"
        }
        return "\(index)\n\(start) --> \(end)\n\(payload.joined(separator: "\n"))"
    }

    private nonisolated static func shouldFormat(_ segment: SubtitleSegment) -> Bool {
        guard !segment.isGap, segment.end.isFinite, segment.end >= 0 else { return false }
        let text = normalizedLines(segment.text).joined(separator: "\n")
        return !text.isEmpty && text != "\u{200B}"
    }

    private nonisolated static func normalizedEndTime(
        _ end: TimeInterval,
        start: TimeInterval
    ) -> TimeInterval {
        let clampedStart = max(0, start.isFinite ? start : 0)
        let clampedEnd = max(0, end.isFinite ? end : 0)
        return max(clampedEnd, clampedStart + 0.1)
    }

    private nonisolated static func normalizedLines(_ value: String) -> [String] {
        value
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{2028}", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private nonisolated static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
