import Foundation

/// Clean-room adaptation of AISS's subtitle-level behavior: longest-overlap
/// assignments are already represented by each subtitle's acoustic window, and
/// adjacent turns by different speakers become one two-line dialogue subtitle.
nonisolated enum SpeakerDiarizationSubtitleAssembler {
    static let defaultMergeGap: TimeInterval = 1.5

    static func apply(
        assignments: [SpeakerDiarizationAssignment],
        to subtitles: [SubtitleSegment],
        mergeGap: TimeInterval = defaultMergeGap
    ) -> SpeakerDiarizationSubtitleAssemblyResult {
        let speakerByID = Dictionary(
            assignments.map { ($0.segmentID, normalizedSpeakerID($0.speakerID)) },
            uniquingKeysWith: { _, newer in newer }
        )
        let ordered = subtitles.sorted {
            if $0.start != $1.start { return $0.start < $1.start }
            if $0.end != $1.end { return $0.end < $1.end }
            return $0.index < $1.index
        }
        var prepared: [SubtitleSegment] = []
        prepared.reserveCapacity(ordered.count)
        for segment in ordered {
            guard !segment.isGap,
                  let speaker = speakerByID[segment.id] else {
                prepared.append(segment)
                continue
            }
            let turns = inlineDialogueTurns(segment.text)
            if turns.count == 2 {
                let secondSpeaker = nextSpeaker(after: speaker)
                prepared.append(
                    SubtitleSegment(
                        id: segment.id,
                        index: segment.index,
                        start: segment.start,
                        end: segment.end,
                        text: turns.map { "- \($0)" }.joined(separator: "\n"),
                        speaker: speaker,
                        speakerLineAssignments: [speaker, secondSpeaker],
                        isGap: false,
                        source: segment.source
                    )
                )
            } else {
                prepared.append(segment.updatingSpeaker(speaker))
            }
        }

        var output: [SubtitleSegment] = []
        output.reserveCapacity(prepared.count)
        var removedToKept: [UUID: UUID] = [:]
        var twoLineCount = 0
        for segment in prepared {
            guard !segment.isGap,
                  let currentSpeaker = normalizedOptionalSpeakerID(segment.speaker),
                  visibleDialogueLines(segment.text).count == 1,
                  let previous = output.last,
                  !previous.isGap,
                  let previousSpeaker = normalizedOptionalSpeakerID(previous.speaker),
                  previousSpeaker != currentSpeaker,
                  visibleDialogueLines(previous.text).count == 1,
                  segment.start >= previous.end,
                  segment.start - previous.end < max(0, mergeGap) else {
                output.append(segment)
                if segment.speakerLineAssignments?.compactMap({ $0 }).count == 2 {
                    twoLineCount += 1
                }
                continue
            }

            let previousText = visibleDialogueLines(previous.text)[0]
            let currentText = visibleDialogueLines(segment.text)[0]
            output[output.count - 1] = SubtitleSegment(
                id: previous.id,
                index: previous.index,
                start: previous.start,
                end: max(previous.end, segment.end),
                text: "- \(previousText)\n- \(currentText)",
                speaker: previousSpeaker,
                speakerLineAssignments: [previousSpeaker, currentSpeaker],
                isGap: false,
                source: previous.source ?? segment.source
            )
            removedToKept[segment.id] = previous.id
            twoLineCount += 1
        }
        return SpeakerDiarizationSubtitleAssemblyResult(
            subtitles: output,
            removedSegmentToKeptSegment: removedToKept,
            twoLineDialogueCount: twoLineCount
        )
    }

    static func inlineDialogueTurns(_ text: String) -> [String] {
        let compact = text
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard compact.hasPrefix("-") else { return [] }
        let components = compact
            .split(separator: "-", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return components.count == 2 ? components : []
    }

    private static func visibleDialogueLines(_ text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map {
                String($0)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .replacingOccurrences(of: #"^[-–—]\s*"#, with: "", options: .regularExpression)
            }
            .filter { !$0.isEmpty }
    }

    private static func normalizedSpeakerID(_ raw: String) -> String {
        SpeakerPresentation.normalizedID(raw) ?? "00"
    }

    private static func normalizedOptionalSpeakerID(_ raw: String?) -> String? {
        SpeakerPresentation.normalizedID(raw)
    }

    private static func nextSpeaker(after speaker: String) -> String {
        switch normalizedSpeakerID(speaker) {
        case "00": return "01"
        case "01": return "00"
        case "02": return "00"
        default: return "01"
        }
    }
}
