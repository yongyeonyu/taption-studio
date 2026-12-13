import Foundation
import FinalierProjectFormatKit

enum SRTFormatter {
    nonisolated static func format(
        _ segments: [SubtitleSegment],
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil,
        emphasis: SubtitleEmphasis = .empty
    ) -> String {
        guard !segments.isEmpty else { return "" }

        var blocks: [String] = []
        blocks.reserveCapacity(segments.count)
        let exportCueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(
            for: segments,
            shouldInclude: shouldFormat
        )

        // REVIEW1128 #8: a cue shorter than the 0.1 s minimum is padded, but
        // never past the start of the next exported cue (typing-effect rows
        // are 1 to 3 frames long and overlapped their successors).
        let exported = segments.filter { exportCueIndexByID[$0.id] != nil }
        for (position, segment) in exported.enumerated() {
            guard let cueIndex = exportCueIndexByID[segment.id] else { continue }
            let nextStart = position + 1 < exported.count ? exported[position + 1].start : nil
            blocks.append(
                formatCue(
                    index: cueIndex,
                    segment: segment,
                    nextCueStart: nextStart,
                    speakerColorMode: speakerColorMode,
                    styleSettings: styleSettings,
                    emphasis: emphasis.spans(for: segment.id)
                )
            )
        }

        return blocks.joined(separator: "\n\n")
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
