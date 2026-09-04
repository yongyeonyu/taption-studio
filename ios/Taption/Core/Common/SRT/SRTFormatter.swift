import Foundation
import TaptionProjectFormatKit

enum SRTFormatter {
    nonisolated static func format(
        _ segments: [SubtitleSegment],
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil
    ) -> String {
        guard !segments.isEmpty else { return "" }

        var blocks: [String] = []
        blocks.reserveCapacity(segments.count)
        let exportCueIndexByID = SubtitleSegmentIndexing.exportCueIndexByID(
            for: segments,
            shouldInclude: shouldFormat
        )

        for segment in segments {
            guard let cueIndex = exportCueIndexByID[segment.id] else { continue }
            blocks.append(
                formatCue(
                    index: cueIndex,
                    segment: segment,
                    speakerColorMode: speakerColorMode,
                    styleSettings: styleSettings
                )
            )
        }

        return blocks.joined(separator: "\n\n")
    }

    nonisolated static func formatCue(
        index: Int,
        segment: SubtitleSegment,
        speakerColorMode: SRTSpeakerColorMode = .plain,
        styleSettings: SubtitleStyleSettings? = nil
    ) -> String {
        let start = timestampString(for: segment.start)
        let end = timestampString(for: normalizedEndTime(segment.end, start: segment.start))

        var lines: [String] = [
            String(index),
            "\(start) --> \(end)"
        ]

        let textLines = SRTSpeakerColorCodec.formattedLines(
            for: segment,
            mode: speakerColorMode,
            styleSettings: styleSettings
        )
        if !textLines.isEmpty {
            lines.append(contentsOf: textLines)
        }

        return lines.joined(separator: "\n")
    }

    nonisolated static func timestampString(for time: TimeInterval) -> String {
        TaptionSRTTimestampCodec.format(time)
    }

    private nonisolated static func normalizedEndTime(_ end: TimeInterval, start: TimeInterval) -> TimeInterval {
        let clampedStart = max(0, start.isFinite ? start : 0)
        let clampedEnd = max(0, end.isFinite ? end : 0)
        return max(clampedEnd, clampedStart + 0.1)
    }

    private nonisolated static func shouldFormat(_ segment: SubtitleSegment) -> Bool {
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
