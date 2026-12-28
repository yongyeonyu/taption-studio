import Foundation
import FinalierProjectFormatKit

enum SRTFormatter {
    nonisolated static func format(
        _ segments: [SubtitleSegment],
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil,
        emphasis: SubtitleEmphasis = .empty
    ) -> String {
        formatOutput(outputCues(segments), speakerColorMode: speakerColorMode,
                     styleSettings: styleSettings, emphasis: emphasis)
    }

    /// One ordered list for the text file, per-cue metadata and review import.
    /// Padding is capped by the next *emitted* cue. Never retime the document.
    nonisolated static func outputCues(_ segments: [SubtitleSegment]) -> [SubtitleSegment] {
        let visible = segments.filter(shouldFormat)
        return visible.enumerated().map { offset, row in
            let next = offset + 1 < visible.count ? visible[offset + 1].start : nil
            let start = max(0, row.start.isFinite ? row.start : 0)
            let end = normalizedEndTime(row.end, start: start, nextCueStart: next)
            if row.index == offset + 1, row.start == start, row.end == end { return row }
            return row.relocatingForClipReorder(id: row.id, index: offset + 1, start: start, end: end)
        }
    }

    nonisolated static func formatOutput(
        _ cues: [SubtitleSegment],
        speakerColorMode: SRTSpeakerColorMode,
        styleSettings: SubtitleStyleSettings?,
        emphasis: SubtitleEmphasis
    ) -> String {
        cues.enumerated().map { offset, segment in
            formatCue(
                index: offset + 1,
                segment: segment,
                nextCueStart: offset + 1 < cues.count ? cues[offset + 1].start : nil,
                speakerColorMode: speakerColorMode,
                styleSettings: styleSettings,
                emphasis: emphasis.spans(for: segment.id)
            )
        }.joined(separator: "\n\n")
    }

    nonisolated static func formatCue(
        index: Int,
        segment: SubtitleSegment,
        nextCueStart: TimeInterval? = nil,
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil,
        emphasis: [SubtitleEmphasisSpan] = []
    ) -> String {
        let start = timestampString(for: segment.start)
        let end = timestampString(
            for: normalizedEndTime(segment.end, start: segment.start, nextCueStart: nextCueStart)
        )

        var lines: [String] = [
            String(index),
            "\(start) --> \(end)"
        ]

        let textLines = SRTSpeakerColorCodec.formattedLines(
            for: segment,
            mode: speakerColorMode,
            styleSettings: styleSettings,
            emphasis: emphasis
        )
        if !textLines.isEmpty {
            lines.append(contentsOf: textLines)
        }

        return lines.joined(separator: "\n")
    }

    nonisolated static func timestampString(for time: TimeInterval) -> String {
        TaptionSRTTimestampCodec.format(time)
    }

    nonisolated static func normalizedEndTime(_ end: TimeInterval, start: TimeInterval) -> TimeInterval {
        let clampedStart = max(0, start.isFinite ? start : 0)
        let clampedEnd = max(0, end.isFinite ? end : 0)
        return max(clampedEnd, clampedStart + 0.1)
    }

    /// The padded end, capped at the next cue's start when that cue begins
    /// after this one. The cue's own end is never shortened.
    nonisolated static func normalizedEndTime(
        _ end: TimeInterval,
        start: TimeInterval,
        nextCueStart: TimeInterval?
    ) -> TimeInterval {
        let padded = normalizedEndTime(end, start: start)
        guard let nextCueStart, nextCueStart.isFinite, nextCueStart > max(0, start.isFinite ? start : 0) else {
            return padded
        }
        let ownEnd = max(0, end.isFinite ? end : 0)
        return min(padded, max(ownEnd, nextCueStart))
    }

    nonisolated static func shouldFormat(_ segment: SubtitleSegment) -> Bool {
        guard !segment.isGap,
              segment.end.isFinite,
              segment.end >= 0 else {
            return false
        }
        let text = SRTSpeakerColorCodec.formattedLines(
            for: segment,
            mode: .plain
        ).joined(separator: "\n")
        return !text.isEmpty && text != "\u{200B}"
    }
}
