import Foundation

/// N13 — recalibrate subtitle timings using measured TTS lengths as ground
/// truth. Pure and deterministic. Even projects that never export the synthesized
/// audio benefit: the measured durations are a better length estimate than the
/// lora/dl priors, so captions can be retimed to real speech length.
public nonisolated enum TTSTimingRecalibrator {
    public enum Mode: Equatable, Sendable {
        /// Keep each row's start; set its end to the measured length, clamped so
        /// it never overruns the next row's start (subtitles anchored to video).
        case anchorStarts
        /// Lay rows back-to-back, each taking its measured length, preserving the
        /// original inter-row gaps (a fully synthesized dub track drives timing).
        case ripple
    }

    /// Recalibrate `segments` so each row with a `measuredDurations` entry takes
    /// that duration. Rows without a measurement (and gap spacers) keep their
    /// original length but still shift under `.ripple`.
    public static func recalibrate(
        segments: [SubtitleSegment],
        measuredDurations: [UUID: TimeInterval],
        mode: Mode
    ) -> [SubtitleSegment] {
        guard !segments.isEmpty else { return segments }
        // Preserve document order by start time then index (defensive; callers
        // pass already-ordered tracks).
        let ordered = segments.enumerated().sorted { lhs, rhs in
            if lhs.element.start != rhs.element.start { return lhs.element.start < rhs.element.start }
            return lhs.offset < rhs.offset
        }.map(\.element)

        var result: [SubtitleSegment] = []
        result.reserveCapacity(ordered.count)
        var cursor = ordered[0].start

        for (i, segment) in ordered.enumerated() {
            let originalDuration = max(0, segment.end - segment.start)
            let duration = max(0, measuredDurations[segment.id] ?? originalDuration)

            let newStart: TimeInterval
            var newEnd: TimeInterval
            switch mode {
            case .ripple:
                newStart = cursor
                newEnd = newStart + duration
            case .anchorStarts:
                newStart = segment.start
                newEnd = newStart + duration
                if i + 1 < ordered.count {
                    // Don't overrun the next row (overflow already flagged by N8).
                    newEnd = min(newEnd, max(newStart, ordered[i + 1].start))
                }
            }

            result.append(segment.updatingTiming(start: newStart, end: newEnd))

            if i + 1 < ordered.count {
                let originalGap = max(0, ordered[i + 1].start - segment.end)
                cursor = newEnd + originalGap
            }
        }
        return result
    }
}

extension SubtitleSegment {
    /// Copy with new timing, preserving every other field (text, speaker, line
    /// assignments, gap flag, source).
    nonisolated func updatingTiming(start newStart: TimeInterval, end newEnd: TimeInterval) -> SubtitleSegment {
        SubtitleSegment(
            id: id,
            index: index,
            start: newStart,
            end: newEnd,
            text: text,
            speaker: speaker,
            speakerLineAssignments: speakerLineAssignments,
            isGap: isGap,
            source: source
        )
    }
}
